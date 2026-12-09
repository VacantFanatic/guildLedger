# Members and guild features

Version history lives in `CHANGELOG.md`.

- **Roster/Alts/Profile**: roster, alt linking, change log, member profile; member key `Name-Surname`. Export button opens CSV or text (`UI.OpenTextWindow`). `Roster.IsActive/RankOf/OfficerRank`.
- **Ranks**: profile Promote/Demote (two clicks, `ProfileView.ChangeRank/RankState`) over `Roster.RankChange` (pure: only members below your rank, to ranks below yours, never guild master), `Roster.ChangeRank` (one rank at a time, honours `CanGuildPromote/Demote`), `Roster.RankName/MaxRankIndex`. Result shows in the Log on next scan. Unverified in game.
- **Roles**: Role column/filter; Role fit tab (key `roles`) compares active members to a target group, role tags stored as profile tags.
- **Attendance**: Attendance tab (key `raids`, after Schedule in Events), Start raid in sign-up panel, auto-record 10 min after start, raid panel for fixes.
- **Overview**: first tab. `History.lua` daily snapshot from `Roster.Scan`; `OverviewView.lua` stat tabs, 30-day chart, splits, officers needing a look.
- **Member review** (key `review`): officer-only. `Review.lua` (pure `Candidates`), `ReviewView.lua`; suggests promotions and conversations, 30-day Dismiss; rules are Settings cycle buttons.
- **Absences**: `Absences.lua`/`AbsenceView.lua` (profile Away, row menu; feature `absences`). Away members are skipped in sign-up missing list, role fit (`skipAway`) and attendance; shown on profile, roster Last column, Overview.
- **Recruits**: `Recruits.lua`/`RecruitsView.lua`, prospects by status, shortfall from Roles targets. `Recruits.AddQuick/AddFromUnit` (officers, `tabRecruits`). Entry points: roster row menu, game player menus via Menu system (`Recruits.InitMenus`, unverified), `/gl prospect`.
- **Blocklist**: `Blocklist.lua`/`BlocklistView.lua` (feature `blocklist`); warns in chat and Log when a listed name or linked alt/main joins; second Save asked in the recruit form.
- **Activity**: `Activity.lua`/`ActivityView.lua`, heatmap of average online by weekday and part of day (Morning 6-12, Afternoon 12-17, Evening 17-22, Late 22-6, viewer local time). Data: peak online per UTC hour (`db.activity.slots`, 12 weeks), recorded each roster scan, shared on prefix `GuildLedgerAct`, merged by larger value per hour. No manual sync: at login and hourly each client broadcasts per-day summaries (`D`: hash and sum per UTC day, 85 days, four messages); a client hearing a differing day sends its data after a random delay (`T`, dropped if an answer arrives) and asks (`N`) when the other side has more. `/glprobe4` checks sharing (run on two clients). Unverified in game.
