#!/usr/bin/env python3
"""Extract single files from the Godot export templates (.tpz, over 1 GB) with
HTTP range requests, so a job downloads only the templates it needs.

usage: fetch_templates.py <godot-version> <dest-dir> [template ...]
       fetch_templates.py 4.7.2 ~/.local/share/godot/export_templates/4.7.2.stable web_nothreads_release.zip
With no templates it lists the archive.
"""
import io
import os
import sys
import time
import urllib.error
import urllib.request

import zipfile

RELEASE_URL = "https://github.com/godotengine/godot/releases/download/{0}-stable/Godot_v{0}-stable_export_templates.tpz"
CHUNK = 8 * 1024 * 1024
ATTEMPTS = 5


class HttpFile(io.RawIOBase):
    """A read-only, seekable file backed by HTTP range requests.

    GitHub redirects release downloads to short-lived signed URLs, so the
    redirect is resolved again whenever a request fails.
    """

    def __init__(self, url):
        self.origin, self.pos = url, 0
        self._resolve()

    def _resolve(self):
        request = urllib.request.Request(self.origin, method="HEAD")
        with urllib.request.urlopen(request, timeout=60) as response:
            self.size = int(response.headers["Content-Length"])
            self.url = response.geturl()

    def seekable(self):
        return True

    def readable(self):
        return True

    def tell(self):
        return self.pos

    def seek(self, offset, whence=io.SEEK_SET):
        if whence == io.SEEK_SET:
            self.pos = offset
        elif whence == io.SEEK_CUR:
            self.pos += offset
        else:
            self.pos = self.size + offset
        return self.pos

    def readinto(self, buffer):
        if self.pos >= self.size:
            return 0
        end = min(self.pos + len(buffer), self.size) - 1
        for attempt in range(1, ATTEMPTS + 1):
            try:
                request = urllib.request.Request(self.url, headers={"Range": "bytes=%d-%d" % (self.pos, end)})
                with urllib.request.urlopen(request, timeout=120) as response:
                    if response.status != 206:
                        raise OSError("server ignored the range request (HTTP %d)" % response.status)
                    data = response.read()
                break
            except (OSError, urllib.error.URLError) as error:
                if attempt == ATTEMPTS:
                    raise
                print("range request failed (%s), retrying" % error, file=sys.stderr)
                time.sleep(2 * attempt)
                self._resolve()
        buffer[:len(data)] = data
        self.pos += len(data)
        return len(data)


def main():
    if len(sys.argv) < 3:
        sys.exit(__doc__)
    version, destination, templates = sys.argv[1], sys.argv[2], sys.argv[3:]
    archive = zipfile.ZipFile(io.BufferedReader(HttpFile(RELEASE_URL.format(version)), buffer_size=CHUNK))
    if not templates:
        for info in archive.infolist():
            print("%12d  %s" % (info.file_size, info.filename))
        return
    os.makedirs(destination, exist_ok=True)
    for template in templates:
        member = template if template.startswith("templates/") else "templates/" + template
        target = os.path.join(destination, os.path.basename(member))
        partial = target + ".part"
        with archive.open(member) as source, open(partial, "wb") as output:
            while True:
                chunk = source.read(CHUNK)
                if not chunk:
                    break
                output.write(chunk)
        os.replace(partial, target)
        print("installed %s (%d bytes)" % (target, os.path.getsize(target)))


if __name__ == "__main__":
    main()
