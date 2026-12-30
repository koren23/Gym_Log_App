/// Hand-maintained "what's new" history shown in Settings. Prepend a new
/// entry here (and bump `pubspec.yaml`'s `version:`) each time a further
/// change ships — this file is the single source of truth for the
/// changelog screen's content.
class ChangelogEntry {
  const ChangelogEntry({
    required this.version,
    required this.date,
    required this.changes,
  });

  final String version;
  final String date;
  final List<String> changes;
}

const List<ChangelogEntry> kChangelog = [
  ChangelogEntry(
    version: '5.8.1',
    date: '2026-12-30',
    changes: [
      'The body map has a proper illustrated figure now: every muscle is '
          'its own shape on a detailed front and back view, in the same '
          'red, yellow and grey (and the green progress colours on Stats).',
    ],
  ),
  ChangelogEntry(
    version: '5.8.0',
    date: '2026-12-30',
    changes: [
      'More competitive leagues: seven new ones above Immortal (Celestial, '
          'Ascendant, Eternal, Apex, Transcendent, Godlike and Omnipotent), '
          'so there is always another rung to climb. Your current league '
          'does not change.',
      'Divisions: every league is split into three, III, II and I, like '
          '"Gold II". They show on the League card and the ladder, and the '
          'card tells you how much XP the next division needs.',
    ],
  ),
  ChangelogEntry(
    version: '5.7.0',
    date: '2026-12-30',
    changes: [
      'Body map: a front and back figure shows which muscles a workout '
          'targets. Primary muscles are red, secondary yellow and the rest '
          'grey. Open "Muscles targeted" in Log workout (it follows the '
          'exercises you tick), on the plan page, after you save a workout '
          'and on any workout in History.',
      'Stats: the Muscle balance card now has the body map too, coloured by '
          'how each muscle did in the last 4 weeks compared with your own '
          'average (grey not trained, red below, yellow near, green at or '
          'above).',
    ],
  ),
  ChangelogEntry(
    version: '5.6.0',
    date: '2026-12-29',
    changes: [
      'Everything now follows you between phones. Adding, editing, '
          'reordering or deleting a workout day, deleting a body weight '
          'entry and deleting an exercise all reach your other phone. '
          'Before, a delete was sent once and, if it failed or the rows had '
          'moved, never arrived; now it is remembered and retried, and '
          'found by name or id instead of a row number.',
      'Deleted workout days, exercises and weights no longer come back '
          'from the sheet on the next sync.',
      'Switch account (Settings): your saved Google accounts with the sheet '
          'each one opens. Pick an account and the app opens the sheet and '
          'data saved for that account.',
    ],
  ),
  ChangelogEntry(
    version: '5.5.1',
    date: '2026-12-28',
    changes: [
      'Fixed two phones not matching: "Sync now" used an old copy of the '
          'sheet, so changes from your other phone never showed up. It now '
          'reads the sheet fresh and also shares your plans and settings. '
          'Settings shows "Synced just now" or the real reason it failed.',
      'Deleting a workout now finds it by its id and is remembered until '
          'the sheet confirms, instead of being lost if the connection '
          'failed or the other phone had moved rows. Saving a workout also '
          'reloads the sheet first.',
      'The app checks the sheet about once a minute while open and a few '
          'seconds after you delete, save or change a plan.',
      'No more switching accounts by hand: whichever Google account you '
          'sign in with, its own data shows. The Accounts screen is gone.',
    ],
  ),
  ChangelogEntry(
    version: '5.5.0',
    date: '2026-12-28',
    changes: [
      'Three ratings: after you rate a workout you see your rating, the '
          'app\'s rating and the overall (their average). The app rates in '
          'half stars from improvement on recent sessions, plan goals, new '
          'PRs and doing your usual amount, with a short reason line.',
      'Plan mode counts a swap: if you do a different exercise for the same '
          'muscle (a lat pulldown machine instead of the planned lat '
          'pulldown) it fills that plan slot, and the next suggestion moves '
          'on.',
      'Two phones, one account: the app now syncs on its own when it opens, '
          'when you come back to it and after you save. A workout deleted or '
          'edited on one phone follows to the other. Plans, plan toggles, '
          'temporary days, default sets and reps, the XP start date and your '
          'league are shared too (newest change wins).',
      'Accounts (Settings): add several Google accounts on one phone, each '
          'with its own data, and switch between them. The first time, you '
          'say which account the data already on the phone belongs to. '
          'Removing an account only hides it; add it back to get it all '
          'back.',
    ],
  ),
  ChangelogEntry(
    version: '5.4.1',
    date: '2026-12-27',
    changes: [
      'Plan page: adding exercises is easier. They are grouped by muscle and '
          'only this workout\'s muscles show, with chips to narrow to one '
          'muscle, a search, and "Show other muscles" if you want more. '
          'Tick several and add them in one go.',
    ],
  ),
  ChangelogEntry(
    version: '5.4.0',
    date: '2026-12-27',
    changes: [
      'Plan a workout ahead: for each workout day (Settings, tap the '
          'checklist, or "Plan ... workout" in Log workout) pick exercises, '
          'a number of sets, a rep range and an optional target weight.',
      'Log workout: switch on "Follow my plan" and "Suggested next" walks '
          'your plan in order, with its sets and rep range ready. The weight '
          'shows as a hint and nothing is filled in for you. Switch it off '
          'and the usual suggestions come back, exactly as before.',
    ],
  ),
  ChangelogEntry(
    version: '5.3.0',
    date: '2026-12-25',
    changes: [
      'Graphs: the detail now follows your zoom. Zoomed out, sessions are '
          'merged into about a dozen points so you see a clear direction; '
          'zoom in and they split back into the real sessions. Tap a merged '
          'point to see the dates it covers and its average.',
    ],
  ),
  ChangelogEntry(
    version: '5.2.2',
    date: '2026-12-15',
    changes: [
      'Log Workout: an exercise you tick now leaves "Suggested next" right '
          'away, with or without data, since it is already in "Workout so '
          'far". Its set fields open there so you can keep typing.',
    ],
  ),
  ChangelogEntry(
    version: '5.2.1',
    date: '2026-12-11',
    changes: [
      'Weeks now run Sunday to Saturday: workouts, streaks and weekly XP are '
          'counted that way, and last week\'s XP is settled on Sunday.',
      'The "last chance" reminder moved from Sunday to Saturday evening.',
    ],
  ),
  ChangelogEntry(
    version: '5.2.0',
    date: '2026-12-10',
    changes: [
      'Log Workout: each set now shows last time\'s weight and reps right '
          'under its fields.',
      '"Workout so far" now lists an exercise as soon as you tick it, with a '
          'pencil until every set is filled and a green check after.',
    ],
  ),
  ChangelogEntry(
    version: '5.1.3',
    date: '2026-12-06',
    changes: [
      "Widget: Log Workout now always opens on the day shown as \"Next\", "
          'even if you had tapped a different day on the Log Workout screen '
          'earlier. A workout you actually started still keeps its own day.',
    ],
  ),
  ChangelogEntry(
    version: '5.1.2',
    date: '2026-12-04',
    changes: [
      'Fixed promotion and demotion notifications repeating every time the '
          'app was opened. You now get one only when your league changes.',
    ],
  ),
  ChangelogEntry(
    version: '5.1.1',
    date: '2026-12-02',
    changes: [
      "Notifications: the top-left icon is now the app's dumbbell instead "
          'of a blank square.',
    ],
  ),
  ChangelogEntry(
    version: '5.1.0',
    date: '2026-11-30',
    changes: [
      'XP now also rewards keeping your streak (+10 a week) and hitting your '
          'usual number of workouts a week (+20), and beating an exercise\'s '
          'recent numbers (+8).',
      'XP can also be lost for a week with fewer workouts than usual (−10 '
          'per missing workout, max −20) and for an exercise clearly weaker '
          'than its recent numbers (−5, only past a 10% drop). Gains are '
          'always easier to get than losses.',
      'Stats: the League card shows this week\'s workouts against your '
          'usual and what Monday will bring.',
    ],
  ),
  ChangelogEntry(
    version: '5.0.0',
    date: '2026-11-30',
    changes: [
      'Leagues now have stakes: each finished week without a workout costs '
          'XP (30, then 45, then 60 if you keep missing), and you can drop a '
          'league. One workout a week always earns more than you could lose, '
          'and only weeks from this update on count.',
      'Stats: the League card warns when this week has no workout yet, '
          'showing what you\'ll lose on Monday and whether you\'d be demoted.',
      'Notifications: a happy one when you\'re promoted, a sad one when '
          'you\'re demoted, and a Sunday-evening "last chance" reminder when '
          'the week is still empty.',
      'Widget: on light themes it now uses a darker version of the theme.',
    ],
  ),
  ChangelogEntry(
    version: '4.8.0',
    date: '2026-11-27',
    changes: [
      'Settings: tap the hourglass on a workout day to mark it temporary '
          '(one you only do once in a while). The widget\'s "Next" workout '
          'skips temporary days, and logging one doesn\'t move the rotation.',
    ],
  ),
  ChangelogEntry(
    version: '4.7.0',
    date: '2026-11-27',
    changes: [
      "Widget: Log Workout now opens with your next workout (the one shown "
          "as \"Next\") already selected. An unfinished draft keeps its own "
          'day.',
    ],
  ),
  ChangelogEntry(
    version: '4.6.4',
    date: '2026-11-26',
    changes: [
      'Widget: on the 4-row size the best-streak bar now sits above Log '
          'Workout, same as on 3 rows.',
      'Widget: fixed taps while the app is already open sometimes landing '
          'on the wrong screen (e.g. Log Workout opening Home, or Home '
          'leaving Log Workout on screen).',
    ],
  ),
  ChangelogEntry(
    version: '4.6.3',
    date: '2026-11-26',
    changes: [
      'Widget: the 4-row layout now matches the 3-row one on top (streak '
          'and Log Workout), with a Log Bodyweight button right under it, '
          'then league & next workout, then your best streak.',
    ],
  ),
  ChangelogEntry(
    version: '4.6.2',
    date: '2026-11-26',
    changes: [
      'Widget: the Log Workout / Log Bodyweight buttons (and tapping the '
          'widget to go Home) now also work while the app is already open, '
          'instead of only from a closed app.',
    ],
  ),
  ChangelogEntry(
    version: '4.6.1',
    date: '2026-11-26',
    changes: [
      'Widget: the 3-row size no longer shows league / next workout.',
      'Widget: the 4-row layout is reordered — Log buttons on top, then '
          'your streak, then league & next workout, then your best streak.',
    ],
  ),
  ChangelogEntry(
    version: '4.6.0',
    date: '2026-11-26',
    changes: [
      'Way more leagues: 20 in total, from 🪵 Wood up to ♾️ Immortal, '
          'each with its own icon — tap the League card on Stats to see '
          'the full ladder.',
      'Widget: the 4-row layout now spreads its rows evenly over the '
          'whole widget instead of bunching them at the bottom.',
      'Widget: fixed the 3-row size sometimes showing the 4-row layout '
          '(league / next workout) — 3 rows is back to streak, best and '
          'Log Workout only.',
    ],
  ),
  ChangelogEntry(
    version: '4.5.0',
    date: '2026-11-26',
    changes: [
      'Leagues now have icons (🥉 🥈 🥇 💠 💎). The Stats League card '
          'shows where your current league starts and ends and how much '
          'XP is left to the next one — tap it to see every league and '
          'the XP each one needs.',
      'New "Workout ratings" card on Stats: the average star rating of '
          'each workout day, including "not 100%" days.',
      'Stats → Overview: "Most logged" now lists one exercise per line.',
      'The 4-row home-screen widget now also shows your league and which '
          'workout is next in line.',
    ],
  ),
  ChangelogEntry(
    version: '4.4.1',
    date: '2026-11-26',
    changes: [
      'Widget: the 1-row Log Workout button now looks like a proper '
          'button, and the 4-row layout is tidier — the streak sits '
          'higher and the best-streak row is as big as the buttons.',
    ],
  ),
  ChangelogEntry(
    version: '4.4.0',
    date: '2026-11-26',
    changes: [
      'Home-screen widget: a fire next to your streak glows while the '
          'streak is alive and turns grey once it breaks, and "wk" is now '
          'written out as "week".',
      'Widget: the best-streak row now stretches across the full width '
          'and shows the date that streak ended (or "ongoing").',
      'Widget: at its tallest size it adds a Log Bodyweight button.',
      'Widget: tapping anywhere outside the buttons opens the Home page, '
          'and the widget now follows your app theme\'s colors.',
    ],
  ),
  ChangelogEntry(
    version: '4.3.0',
    date: '2026-11-26',
    changes: [
      'Added a home-screen widget — shows your weekly streak (and '
          'best-ever streak at larger sizes) with a one-tap button to log '
          'a workout, resizable to your liking.',
      'Added drag-to-reorder for workout days in Settings — the order '
          'you set there now controls the Home dashboard, the Log '
          'Workout day picker, and Graphs.',
    ],
  ),
  ChangelogEntry(
    version: '4.2.0',
    date: '2026-11-19',
    changes: [
      'Added a "Default rep range & set count" setting (Settings → '
          'Exercises) that actually applies to exercises without their '
          'own override — previously there was no way to set this, so '
          'logging always fell back to a fixed 6-8 rep range and '
          'historical averaging. The new default now outranks historical '
          'averaging, same as a per-exercise override already does.',
    ],
  ),
  ChangelogEntry(
    version: '4.1.0',
    date: '2026-11-19',
    changes: [
      'Logging an exercise now opens with the number of sets you '
          'configured for it in Manage Exercises, and a left-blank reps '
          'field now defaults to the midpoint of that exercise\'s own rep '
          'range (rounded, e.g. 3-12 → 8) instead of the generic '
          'default range’s midpoint. Applied to both the log-workout '
          'screen and editing a past visit.',
      'Muscle categories in the log-workout exercise picker now expand '
          'independently — opening one no longer closes the others — '
          'and automatically expand to show matches while you\'re '
          'searching.',
    ],
  ),
  ChangelogEntry(
    version: '4.0.3',
    date: '2026-11-16',
    changes: [
      'Fixed "Manage exercises" showing extra, non-muscle categories like '
          '"Push"/"Pull"/"Legs" for exercises with no properly-known '
          'muscle group — those now group under "Uncategorized" instead.',
      'Fixed the Stats tab\'s "Longest streak" not counting your current '
          'streak when it\'s the biggest one yet.',
      'Graphs: dots now shrink and fade out as you zoom out, instead of '
          'piling up into a cluttered smear once lots of points are '
          'packed into view.',
    ],
  ),
  ChangelogEntry(
    version: '4.0.2',
    date: '2026-11-16',
    changes: [
      'Fixed "Reset settings to default" not actually restoring exercises\' '
          'default rep ranges/set counts — the reset now updates every '
          'curated exercise in your local list, not just a fallback '
          'setting.',
    ],
  ),
  ChangelogEntry(
    version: '4.0.1',
    date: '2026-11-16',
    changes: [
      'Added a "Reset settings to default" option in Settings, with a '
          'confirmation step and a choice of which categories to reset '
          '(appearance, profile info, default rep range) — your sheet '
          'data, exercises, and workout days are never touched.',
      'Graphs now has a "Workouts" category, listing every workout day '
          'you\'ve set up (e.g. Push, Pull, Legs) — pick one to see its '
          'star rating over time.',
    ],
  ),
  ChangelogEntry(
    version: '4.0.0',
    date: '2026-11-16',
    changes: [
      'Removed the exercise "Details" sheet (auto-fetched photos and '
          'notes) — it only ever covered part of the exercise list and its '
          'photo lookups weren\'t worth keeping.',
      'Curated exercises now come with a suggested rep range and set '
          'count built in, editable per exercise just like muscle group and '
          'units.',
      'Fixed a sync bug that could silently flip a curated exercise to the '
          'wrong muscle group (e.g. to "Pull" or "Cardio") every time your '
          'sheet synced. A one-time fix-up restores the correct muscle '
          'groups for anyone already affected, and a manual muscle-group '
          'edit can no longer be overwritten by a later sync.',
      'Manage Exercises and the exercise list while logging a workout are '
          'now grouped by muscle into collapsible sections, so it\'s faster '
          'to find the one you want.',
      'If your height, sex, birth date, or training start date isn\'t set '
          'yet, the app now asks for it once on launch (powers the Stats '
          'tab\'s BMI and calorie cards) — skip it any time and fill it in '
          'later from Settings.',
      'Fixed screen content being covered by the phone\'s on-screen '
          'navigation buttons on several screens.',
      'The rest timer now holds its result on screen after you stop it, '
          'instead of clearing immediately — tap again to reset it.',
      'Fixed the rest timer button overlapping the "Publish log" button.',
    ],
  ),
  ChangelogEntry(
    version: '3.2.0',
    date: '2026-11-14',
    changes: [
      'Exercises without a pre-loaded photo now fetch one automatically '
          'the first time you open their Details.',
      'Fixed the Details sheet overlapping the phone\'s on-screen '
          'navigation buttons.',
    ],
  ),
  ChangelogEntry(
    version: '3.1.2',
    date: '2026-11-14',
    changes: [
      'Fixed exercise notes and photos getting wiped out by Google Sheets '
          'sync — syncing no longer resets them to blank, and a one-time '
          'fix-up restores any that were already lost this way.',
    ],
  ),
  ChangelogEntry(
    version: '3.1.1',
    date: '2026-11-14',
    changes: [
      'Fixed exercise notes and photos not showing up: a resumed in-'
          'progress workout, an edited past visit, and the very first '
          'launch after updating could all keep showing exercises without '
          'their notes/photo even after they\'d been filled in.',
    ],
  ),
  ChangelogEntry(
    version: '3.1.0',
    date: '2026-11-14',
    changes: [
      'Fixed the home screen sometimes showing a stale date for a Push/'
          'Pull/Legs section when a logged workout didn\'t fit entirely '
          'inside one day\'s declared muscle groups.',
      'Stats: removed the estimated workout duration stat. The rough '
          'calorie estimate stays, now based on your reps and sets instead '
          'of estimated time.',
      'Added a count-up rest timer to the log-workout screen — start it '
          'between any two sets, stop it whenever you\'re ready to go '
          'again.',
      'New Trophy room: an auto-computed, always-up-to-date board of your '
          'all-time best weight and volume per exercise, from your actual '
          'logged history. Open it from the Records card on Stats.',
      'Every exercise can now have its own notes and a photo, editable '
          'from Settings and shown read-only while logging. Starter '
          'exercises come with notes/photos pre-filled from wger.de '
          '(CC BY-SA 4.0) where a good match existed.',
    ],
  ),
  ChangelogEntry(
    version: '3.0.0',
    date: '2026-11-14',
    changes: [
      'Big one: the app now saves everything to your device first, so it '
          'fully works offline — logging a workout, adding an exercise and '
          'giving it a muscle group, and tracking body weight no longer '
          'need a connected Google Sheet at all.',
      'A connected Sheet is now an optional backup: your data is mirrored '
          'to it in the background when possible, and if a push fails '
          '(no connection, etc.) it\'s queued and retried automatically — '
          'nothing you log is ever lost by being offline.',
      'If you connect or reconnect a Sheet that already has history on '
          'it, the app reconciles the two: the Sheet\'s data wins on any '
          'conflict, and nothing local ever gets deleted just because '
          'it\'s missing from the Sheet.',
      'Fixed editing a logged visit\'s weights, reps, or per-set target '
          'overrides sometimes not actually saving.',
    ],
  ),
  ChangelogEntry(
    version: '2.5.0',
    date: '2026-11-13',
    changes: [
      'Fixed home-screen weights for pyramid/varied-weight sets showing a '
          'blended average instead of what you actually logged — it now '
          'shows the real per-set list (e.g. "60/55/50kg").',
      'Fixed editing a logged visit silently dropping any per-set target '
          'weight/rep-range override you had set.',
      'Logging an all-time-high or all-time-low body weight now shows a '
          'celebratory +20 XP alert.',
    ],
  ),
  ChangelogEntry(
    version: '2.4.1',
    date: '2026-11-07',
    changes: [
      'Simplified the exercise editor: removed the "also works" secondary '
          'muscle picker, and added a Cardio option alongside muscle groups.',
    ],
  ),
  ChangelogEntry(
    version: '2.4.0',
    date: '2026-11-07',
    changes: [
      'Records: PRs now require reps (instead of an optional volume field).',
      'Fixed a text-layout glitch in the Overview card\'s "Most logged" row.',
      'Your streak now also counts workouts logged by typing weights '
          'straight into the Google Sheet, not just ones logged in the app.',
      'Muscle balance now explains what the red/orange/green colors mean.',
      'Body & calories: added a maintenance-calorie calculator (BMR/TDEE), '
          'plus calorie targets for losing/gaining 0.25kg and 0.5kg per '
          'week — needs your sex and birth date set in Settings.',
    ],
  ),
  ChangelogEntry(
    version: '2.3.0',
    date: '2026-11-07',
    changes: [
      'Records now lets you manually log your own PRs with a button, '
          'instead of auto-detecting them.',
      'Muscle balance always shows your current-level score now (the '
          'Current level/Improvement toggle was removed).',
    ],
  ),
  ChangelogEntry(
    version: '2.2.0',
    date: '2026-11-07',
    changes: [
      'The "Workout logged" screen now shows how much XP you just earned, '
          'broken down into the workout itself, any new PRs, a bonus for '
          'keeping your weekly streak alive, and a bonus for beating your '
          'recent average volume.',
    ],
  ),
  ChangelogEntry(
    version: '2.1.1',
    date: '2026-11-07',
    changes: [
      'Replaced the muscle-balance body diagram with a simple per-zone '
          'list (colored dot, score, tap for a breakdown) after reports '
          'that the diagram wasn\'t displaying correctly.',
    ],
  ),
  ChangelogEntry(
    version: '2.1.0',
    date: '2026-11-07',
    changes: [
      'Added a "Training since" date in Settings → Profile, for when you '
          'started working out before you started logging in this app — '
          'the Stats tab\'s "Working out since" now uses it (falling back '
          'to your first logged workout if unset), alongside a new '
          '"Training for" row showing how long that\'s been.',
    ],
  ),
  ChangelogEntry(
    version: '2.0.3',
    date: '2026-11-06',
    changes: [
      'Redesigned the muscle-balance body diagram again: front and back '
          'are now shown side by side instead of toggled, each drawn as a '
          'proper outlined figure with segmented muscle regions (split '
          'abs, distinct pecs/delts/biceps/triceps/quads/lats/traps/'
          'glutes/hamstrings/calves) colored by your training score — and '
          'the whole thing is noticeably more compact.',
    ],
  ),
  ChangelogEntry(
    version: '2.0.2',
    date: '2026-11-06',
    changes: [
      'BMI now shows which WHO category it falls in (underweight / normal '
          '/ overweight / obese), colored accordingly.',
      'Fixed the PWA re-creating your workout days from scratch after you '
          'deleted them, by no longer treating "still loading" the same as '
          '"confirmed empty" when deciding whether to seed the defaults.',
      'The Home streak banner\'s fire icon is now colored like actual fire '
          '(red to amber) instead of a flat tint.',
      'Estimated workout duration now also accounts for the actual time '
          'spent on timed/cardio sets (previously only reps-based sets '
          'counted toward it), plus a per-exercise setup allowance.',
      'Redrew the muscle-balance body diagram as a proper anatomical '
          'silhouette (head, shoulders, chest, core, back, arms, legs) '
          'instead of blocky rectangles.',
      'Added a "%" suffix to the muscle-group progress graph\'s axis and '
          'tooltip so it\'s clear the values are percentages.',
      'Reduced a case where a muscle-group progress graph could show a '
          'fake-looking spike right at the point where an exercise\'s '
          'logging style changed from older averaged data to newer '
          'per-set data.',
    ],
  ),
  ChangelogEntry(
    version: '2.0.1',
    date: '2026-11-06',
    changes: [
      'Fixed muscle-progress graphs looking broken/inaccurate when a '
          'recent point was an outlier — the chart no longer rescales '
          'around just the most recent point, so one spike no longer '
          'crushes every other point toward the bottom edge.',
      'Fixed the per-muscle % graph\'s values sometimes rendering flush '
          'against the bottom edge at 0% — the axis now always leaves a '
          'little breathing room above and below the real range.',
      'Redesigned the Stats tab: each card now leads with a large, '
          'colored headline number and its own accent color, with a '
          'subtle fade-in on open.',
      'The muscle-balance body diagram no longer renders fully blank/gray '
          'when there isn\'t yet enough history for an improvement trend — '
          'it falls back to showing current level with a note instead.',
      'Raised the assumed average rest time used for "estimated workout '
          'duration" from 1.5 to 2.5 minutes per set, for a more realistic '
          'estimate.',
      'Removed the all-time Weight PR / Volume PR count rows from the '
          'Records card (the per-exercise PR list below them stays).',
      'Added a colored current-streak banner to the Home tab, and gave '
          'the Stats tab\'s Consistency card the same colorful "pop" '
          'treatment.',
      'Added a Height field in Settings → Profile, so a BMI row can now '
          'show on the Stats tab once both height and a body weight entry '
          'are available.',
      'Added 10 more theme presets (34 total).',
    ],
  ),
  ChangelogEntry(
    version: '2.0.0',
    date: '2026-11-06',
    changes: [
      'New "Stats" tab: training overview, League/XP progress with a '
          'barbell progress bar, body/calorie estimates, PR records, '
          'consistency streaks, a tap-to-expand muscle balance body '
          'diagram, and long-term goal nudges.',
      'Fixed graphs and History sometimes showing a muscle group as '
          'trained on a day it wasn\'t actually logged, caused by a date '
          'mismatch between the matrix tab and the real visit.',
      'Redesigned the per-muscle progress graph: each exercise is now '
          'indexed to its own previous session\'s volume (weight × reps), '
          'instead of one shared starting-weight baseline, so switching '
          'exercises for the same muscle no longer distorts the trend.',
      'Fixed editing an exercise\'s muscle group sometimes silently failing '
          'to save when that exercise had never been written to the '
          'reference tab before.',
      'Hid the (meaningless) reps field for exercises tracked by time or a '
          'custom unit.',
      'Added a "Different machine" option on an exercise tile — logs a '
          'fully independent history/graph line for that machine variant, '
          'without losing the original exercise\'s history.',
      'Added secondary muscles: an exercise can now also credit up to '
          'several assisting muscle groups (at half weight) toward muscle '
          'balance, set from the new Manage Exercises screen in Settings.',
      'Doubled the number of app theme presets to choose from (24 total).',
    ],
  ),
  ChangelogEntry(
    version: '1.4.9',
    date: '2026-10-23',
    changes: [
      'Fixed a note left on one workout sometimes showing up on a later '
          'workout\'s calendar entry in History when that later workout had '
          'no note of its own (opening it to edit already showed the note '
          'box correctly empty — only the calendar display was stale).',
    ],
  ),
  ChangelogEntry(
    version: '1.4.8',
    date: '2026-10-23',
    changes: [
      'Added a time-range slider under every graph — All time, Last 3 years, '
          'Last year, Last 6 months, Last 3 months, Last month, or Last week '
          '— alongside the existing pinch/scroll zoom.',
    ],
  ),
  ChangelogEntry(
    version: '1.4.7',
    date: '2026-10-16',
    changes: [
      'The per-set feedback button is now a simple thumbs-down toggle '
          '(thumbs-up removed).',
      'Fixed the "Last time" weight hint sometimes showing an older, lower '
          'weight instead of what you actually lifted last: logging the '
          'same exercise twice in one calendar week could make the hint '
          'use the earlier of the two instead of the most recent.',
    ],
  ),
  ChangelogEntry(
    version: '1.4.6',
    date: '2026-10-14',
    changes: [
      'Fixed swipe-to-change-tabs being unreliable on Home: a swipe '
          'starting on empty space between Home\'s boxes wasn\'t being '
          'picked up at all.',
      'Switching tabs (by swipe or by tapping the bottom bar) now slides '
          'the new tab in instead of cutting instantly.',
      'Removed the streak banner from Home.',
    ],
  ),
  ChangelogEntry(
    version: '1.4.5',
    date: '2026-10-13',
    changes: [
      'Zoomed-in graphs no longer let the line spill past the axes.',
      'Swipe left/right anywhere to switch between Home, Graphs, and '
          'History — except directly on a chart, where that gesture still '
          'zooms.',
      'Swipe a logged exercise or visit away to remove it, with an Undo '
          'action in the snackbar.',
      'Long-press a set to duplicate it, copy the set above, or clear it.',
      'Weight and reps fields now jump to the next field when you submit, '
          'instead of needing to tap each one.',
      'Shimmer loading placeholders instead of a blank screen while the '
          'first load is in progress.',
      'A streak banner on Home shows your current consecutive-day streak.',
      'The app bar now gets a subtle shadow once you scroll Graphs or '
          'History, for a more native feel.',
      'Chart text and tooltip colors now read correctly against every dark '
          'theme preset.',
    ],
  ),
  ChangelogEntry(
    version: '1.4.4',
    date: '2026-10-13',
    changes: [
      'Fixed workout days (Push/Pull/Legs/Full Body) duplicating on PWA — '
          'muscles that seemed to vanish (e.g. rear delt from Pull) and '
          'exercises that went missing from the log-workout picker were '
          'actually stuck on a different, incomplete duplicate; existing '
          'duplicates are now merged back together automatically.',
      'Fixed a crash when clearing a weight field mid-log.',
      'Added a way to remove an exercise from "Workout so far" while '
          'logging, without affecting the rest of the workout.',
      'The read-only "last time" view no longer shows the per-set thumbs '
          'up/down (the star rating still does).',
      'Added an optional auto-rotating theme that picks a new color preset '
          'once per day.',
      'Polish pass: haptic feedback on key actions, clearer empty states, '
          'a consistent snackbar style, pull-to-refresh on History and '
          'Graphs, a sectioned Settings screen, and subtle page '
          'transitions.',
    ],
  ),
  ChangelogEntry(
    version: '1.4.3',
    date: '2026-10-05',
    changes: [
      'Fixed PWA sometimes creating a duplicate ("phantom") workout: '
          'retrying a save that actually already reached the sheet now '
          'checks first instead of blindly appending it again.',
      'Fixed a muscle-group edit on PWA briefly showing the change, then '
          'reverting to the old muscle group a moment later.',
      'The "Last time" hint while logging an exercise now shows each set\'s '
          'actual weight (e.g. "50 70 80kg") instead of one averaged number.',
    ],
  ),
  ChangelogEntry(
    version: '1.4.2',
    date: '2026-10-01',
    changes: [
      'Fixed the "not 100%" flag (and a visit note) reverting after fully '
          'closing and reopening the app: the startup data fetch was '
          'silently requesting a column range that cut off those fields, '
          'so the correct value was saved to the sheet but never read back.',
    ],
  ),
  ChangelogEntry(
    version: '1.4.1',
    date: '2026-10-01',
    changes: [
      'Fixed the "not 100%" flag still reverting: saving a workout\'s note '
          'afterward could re-fetch from the sheet before the flag had '
          'finished saving there, silently undoing it. Note saves now '
          'always happen first.',
      'Fixed an already-logged exercise using bodyweight or a custom unit '
          'showing as reset to kg when reopening it to edit, which could '
          'also wrongly block saving a bodyweight set logged as 0.',
    ],
  ),
  ChangelogEntry(
    version: '1.4.0',
    date: '2026-09-30',
    changes: [
      'Fixed a newly-created exercise reappearing on the log page after '
          'being deleted.',
      'Added a Settings action to fill in any exercise missing a unit or '
          'muscle group in the Exercises sheet, without touching entries '
          'that are already set.',
      'You can now add a free-text note to a specific exercise, or to a '
          'specific set, while logging or editing a workout — shown in '
          'History alongside that exercise.',
      'Fixed "Feeling sick / not 100%?" not actually excluding that '
          'workout from Home\'s "last workout" card or the next session\'s '
          '"Last time" weight hint.',
      'History/Calendar now shows a "Not 100%" label on a workout marked '
          'that way.',
      'Fixed the "not 100%" checkbox sometimes showing unchecked again '
          'right after saving it, when reopening the same workout to edit.',
    ],
  ),
  ChangelogEntry(
    version: '1.2.0',
    date: '2026-09-29',
    changes: [
      'Fixed exercise-unit edits not always saving (and losing the unit '
          'if the app restarted mid-session) — a failed save is now '
          'queued and retried automatically instead of silently lost.',
      'This changelog is now built from the app\'s real release history '
          'instead of placeholder text.',
      'History now shows the correct day name for older workouts logged '
          'before day-tagging existed, matching what Home shows.',
      'The Graphs page now defaults to Body weight, and charts can be '
          'zoomed in further (including scroll-wheel/trackpad zoom on '
          'desktop and web).',
      'Marking a workout "Feeling sick / not 100%?" now excludes it from '
          'weight/volume/plateau suggestions too, not just star ratings — '
          'the last normal session becomes the reference instead.',
      'The "~" (approximate) marker on a set now gives it a real ±1 rep '
          'tolerance in suggestion logic, not just a cosmetic label.',
      'The History/edit-workout page now supports full exercise editing '
          '(name, muscle, unit, delete) and shows a "last time" preview, '
          'matching the log page.',
      'Fixed a new custom workout day sometimes prefilling with another '
          'day\'s exercises via a muscle-overlap false match.',
    ],
  ),
  ChangelogEntry(
    version: '1.1.0',
    date: '2026-09-29',
    changes: [
      'Fixed the History/Calendar page showing the wrong workout name for '
          'custom workout days (it now matches what Home shows).',
      'You can now rename an exercise, change its muscle group, and change '
          'its unit from the log page\'s edit-exercise dialog — all three '
          'now stick for future logs, not just the current one.',
      'Added a way to delete an accidentally-created exercise, gated '
          'behind a deliberate confirmation (a cooldown, then typing the '
          'exercise name, then a final confirm).',
      'Added this "What\'s new" changelog to Settings.',
      'Suggested-next-exercise logic now skips a muscle group you already '
          'covered this session with a substitute exercise, and correctly '
          'recommends whatever you skipped if you do your usual exercises '
          'out of order.',
    ],
  ),
  ChangelogEntry(
    version: '1.0.8',
    date: '2026-09-23',
    changes: [
      'Removed exercise-unit editing from Settings (now edited from the '
          'log page only).',
    ],
  ),
  ChangelogEntry(
    version: '1.0.7',
    date: '2026-09-23',
    changes: [
      'Added a tappable unit chip directly on each exercise in the log page.',
    ],
  ),
  ChangelogEntry(
    version: '1.0.6',
    date: '2026-09-23',
    changes: [
      "Every exercise's unit (kg/bodyweight/time/custom) now saves to the "
          'Exercises sheet.',
    ],
  ),
  ChangelogEntry(
    version: '1.0.5',
    date: '2026-09-23',
    changes: [
      'Fixed exercise-unit save failing when the Exercises tab doesn\'t '
          'exist yet.',
    ],
  ),
  ChangelogEntry(
    version: '1.0.4',
    date: '2026-09-22',
    changes: [
      'Fixed silent unit-edit save failures.',
      'Grouped Settings exercises by muscle.',
      'Added support for adding/removing an exercise when editing a '
          'logged workout.',
    ],
  ),
  ChangelogEntry(
    version: '1.0.3',
    date: '2026-09-20',
    changes: [
      "Added a unit-edit button directly on each exercise's log-page row.",
    ],
  ),
  ChangelogEntry(
    version: '1.0.2',
    date: '2026-09-20',
    changes: [
      'Updated docs for weight-units/suggestion-variety features and fixed '
          'remaining gaps.',
    ],
  ),
  ChangelogEntry(
    version: '1.0.1',
    date: '2026-09-20',
    changes: [
      'Added per-exercise weight units and varied, actionable post-workout '
          'suggestions.',
    ],
  ),
  ChangelogEntry(
    version: '1.0.0',
    date: '2026-08-26',
    changes: [
      'Initial release: Google Sheets-backed workout tracker for '
          'Android, iOS, and web.',
      'Added one-workout-per-day support, per-set feedback/trends, a '
          'draft-persistence fix, a last-workout preview, and fixes for '
          'phantom workouts/typing jank.',
      'Replaced web Google sign-in with an OAuth PKCE refresh-token flow.',
      'Fixed phantom history entries for weeks with a pre-workoutDayId '
          'visit.',
    ],
  ),
];
