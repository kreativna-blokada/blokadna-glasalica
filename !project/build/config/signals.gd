##
# Copyright (C) 2026 Blokadna Igra (kreativna.blokada@proton.me)
##
#description     : Global custom signals container
#maintainer      : Zeljko
#version         : 1.0
#===============================================================================
extends Node

#emitted when the application should be closed
@warning_ignore("unused_signal")
signal game_close_requested

#emitted when the intro text should be opened again during the game
@warning_ignore("unused_signal")
signal help_requested

#emitted when the days holding scores for fetch_key are known; run days are newest first
@warning_ignore("unused_signal")
signal run_days_fetched(fetch_key: String, fetch_succeeded: bool, run_days: Array[int])

#emitted when the player's own best score and rank for fetch_key are known; standing is {username, score, rank, is_rank_capped},
#or empty without a score there; a capped rank is the count of players above that the cap stopped at
@warning_ignore("unused_signal")
signal player_standing_fetched(fetch_key: String, fetch_succeeded: bool, standing: Dictionary)

#emitted when the leaderboard fetch for fetch_key finishes; the best entries {player_id, username, score}, best first
@warning_ignore("unused_signal")
signal ranks_fetched(fetch_key: String, fetch_succeeded: bool, rank_entries: Array[Dictionary])

#emitted when a score submission finishes; Stored means the database kept a higher score
@warning_ignore("unused_signal")
signal score_submitted(submit_result: Globals.ScoreSubmit)

#emitted when the database gives the player the username and it is stored on this device
@warning_ignore("unused_signal")
signal user_saved(saved_username: String)

#emitted when the database does not give the player the username; Taken means another player has it
@warning_ignore("unused_signal")
signal user_refused(refuse_reason: Globals.NameRefuse)

#emitted while the art pack downloads, with how much of it is on the device
@warning_ignore("unused_signal")
signal art_update_progressed(downloaded_percent: int)

#emitted when an art update step finishes; Offered means newer art was found and waits for the player to agree, Current means the newest art was already in use
@warning_ignore("unused_signal")
signal art_update_finished(update_result: Globals.ArtUpdate)

#emitted when the pack of a theme not in the build is mounted, so its art can be loaded; theme_number is 1-9
@warning_ignore("unused_signal")
signal theme_art_mounted(theme_number: int)

#emitted when a newly downloaded start notice and its url replace the ones in use
@warning_ignore("unused_signal")
signal start_notice_changed

#emitted when ScreenManager has made a scene the current one
@warning_ignore("unused_signal")
signal scene_switched(switched_scene: Node)

#emitted when menu is selected; the action is not defined yet
@warning_ignore("unused_signal")
signal menu_option_selected(menu_option: Globals.MainMenu)

#emitted when the player picks another theme on the start screen; theme_index is its index in Literals.THEME_CAPTIONS, theme 6 the default
@warning_ignore("unused_signal")
signal theme_changed(theme_index: int)

#emitted when the start screen throne is tapped or has stood long enough; the letters it replaced come back
@warning_ignore("unused_signal")
signal throne_dismissed
