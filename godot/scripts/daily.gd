class_name Daily
extends RefCounted
## The Daily Challenge: one run a day that is the same for everyone. The UTC
## date picks the seed and the nut (lent for the day, even if it is still
## locked), and the runs go to a leaderboard of their own for that day.
##
## The board is a separate game version on the server,
## `<version>-daily-<yyyymmdd>`, so the existing lists and checks apply.

## Salt that turns a date into the day's seed (see `Seeds`).
const SEED_SALT := 2026
const NUT_SALT := 2027


## Today's UTC date as "YYYY-MM-DD".
static func today() -> String:
	return Time.get_date_string_from_system(true)


## "20261213" for "2026-12-13".
static func compact(date: String) -> String:
	return date.replace("-", "")


static func seed_for(date: String) -> int:
	return Seeds.positive(Seeds.mix(int(compact(date)), SEED_SALT))


## The nut everyone plays on [param date].
static func character_for(date: String) -> String:
	var index := posmod(Seeds.mix(int(compact(date)), NUT_SALT), Characters.LIST.size())
	return Characters.LIST[index]["id"]


## The leaderboard "version" of the day's board.
static func board_version(date: String) -> String:
	return "%s-daily-%s" % [Consts.GAME_VERSION, compact(date)]


## "Sun 13 Dec" for "2026-12-13".
static func display_date(date: String) -> String:
	var parts := date.split("-")
	if parts.size() != 3:
		return date
	var unix := Time.get_unix_time_from_datetime_string(date + "T12:00:00")
	var weekday: int = Time.get_datetime_dict_from_unix_time(unix)["weekday"]
	const DAYS := ["Sun", "Mon", "Tue", "Wed", "Thu", "Fri", "Sat"]
	const MONTHS := ["Jan", "Feb", "Mar", "Apr", "May", "Jun", "Jul", "Aug", "Sep", "Oct", "Nov", "Dec"]
	return "%s %d %s" % [DAYS[weekday], int(parts[2]), MONTHS[clampi(int(parts[1]) - 1, 0, 11)]]
