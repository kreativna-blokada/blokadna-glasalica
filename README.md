# Glasalica

A mobile-forst and web game about voting procedure in Serbia. Voters pass
through the stops of the voting process one by one, and every answer you give
in the dialogue system earns or costs points: following the procedure earns points,
breaking the rules costs them, and the bigger the violation, the bigger the penalty.

- [Section 1: Content](#section-1-content)
- [Section 2: Implementation](#section-2-implementation)

---

## Disclaimer

**Glasalica is a game, not a legal reference.** Its sole purpose is entertainment.
Nothing in it is a legal source, legal advice or an official interpretation of
election rules.

**AI-generated content.** The dialogues, answer explanations and points were
generated with the help of [ZmAI](https://zmai.crta.rs/), the artificial intelligence assistant of [Crta](https://crta.rs/). AI can be wrong: the
content may contain errors, inaccuracies, simplifications or outdated information.
It is provided "as is", without any warranty of accuracy, completeness or fitness
for a particular purpose.

**Check official sources.** Election rules change and depend on the type of
election. For the rules that actually apply, check the current law and the
instructions.

**No liability.** The authors are not responsible for any decision or action
taken based on the game's content.

**No endorsement.** Mentioning Crta and ZmAI credits the use of their tools as
the source of the content. It does not mean they reviewed, approved or are responsible
for the game or its content.

**Fictional characters.** All voters and situations in the game are fictional.
Any resemblance to real persons or events is coincidental.

## Thanks

Special thanks to [Crta](https://crta.rs/), whose ZmAI assistant and public [Q&A](https://crta.rs/kategorija/q_a/) about
the voting process are the source of the game's dialogues.

Also, thanks to everyone who helped build Glasalica: **Marija M.**, **Igor I.**, **Nemanja M.**, **Đorđe Đ.**, **Aleksandar Lj.**, **Andrej O.**, **Bojan V.**, **Ivana B.**, **Davor V.**, **Marko M.**, **Miloš S.**, **Nemanja L.**, **Miloš P.**, **Vladimir A.**, **Željko V.**, and all the friends and supporters of the students movement.

---

# Section 1: Content

## Where the content comes from

### The voting stops

The game follows the seven stops a voter goes through at a polling station:

1. UV lamp check — has the voter already voted
2. Identity check — ID card or passport
3. Voter register — finding the voter and their signature
4. Invisible spray on the finger
5. Handing out the ballot
6. Filling in the ballot behind the screen
7. The ballot box

### The dialogues

Every stop except the ballot box has dialogues, built from real situations and violations that happen at polling stations.

- **First dialogues** were generated with **ZmAI**, the AI assistant of [Crta](https://crta.rs/) at [zmai.crta.rs](https://zmai.crta.rs/).
- **Additional dialogues** are added by `ZmAI_updater.py` (see Section 2). It asks ZmAI
  again, using the [Crta Q&A articles](https://crta.rs/kategorija/q_a/) about the voting process as the source of facts.
- **Points** for every answer are tweaked so an average player reaches about 2,000,000 points in a run, with a theoretical maximum of 6,500,000 (no. of votes, wink, wink?).

# Section 2: Implementation

## Build scripts

The project has five separate scripts — three for dialogues, one for art updates, one for exporting:

| Script                  | Location                   | Purpose                                                 |
| ----------------------- | -------------------------- | ------------------------------------------------------- |
| `ZmAI_updater.py`       | `code/!project/dialogues/` | adds ZmAI-supported voter dialogues to `content/`       |
| `scramble_dialogues.py` | `code/!project/dialogues/` | packs the voter dialogues into scrambled `.bin` content |
| `ZmAI_releaser.py`      | `code/!project/dialogues/` | runs the two above and publishes the dialogues          |
| `update_art.gd`         | `code/prod/`               | packs changed textures into an art update               |
| `export.sh`             | `code/prod/`               | headless Godot export for Android, iOS and web          |

## Running the build scripts

Add, scramble and publish new dialogues in one run, from `code/` (see Section 1):

```bash
cd '!project/dialogues'
python3 ZmAI_releaser.py          # new dialogues, to debug builds
python3 ZmAI_releaser.py --live   # after testing, to released builds
```

Add new dialogues, from `code/` (then scramble them):

```bash
cd '!project/dialogues'
./ZmAI_updater.py                # one new dialogue per stop and personality (12)
./ZmAI_updater.py --per-pair 2   # two per stop and personality (24)
```

Scramble dialogues, from `code/`:

```bash
cd '!project/dialogues'
./scramble_dialogues.py
```

Pack changed textures into an art update, from `code/` (see Section 4):

```bash
godot --headless --import .
godot --headless --path . -s prod/update_art.gd -- '!project/art/male-red.png' '!project/art/portraits/portraits.png'
```

Export, from `code/` — **important: close the Godot editor first**:

```bash
cd prod
./export.sh            # release: Android AAB + iOS Xcode project + web
./export.sh android    # release Android AAB only
./export.sh ios        # release iOS Xcode project only
./export.sh web        # release web build only
./export.sh debug      # debug Android AAB (no release keystore needed)
```

```bash
cd ../../../release/build/web
zip -r -FS ../blokadna-glasalica-web.zip .
# -> !project/release/build/blokadna-glasalica-web.zip
```

---

## 1. Dialogue scrambling — `scramble_dialogues.py`

### Usage

```bash
cd '!project/dialogues'
./scramble_dialogues.py
```

Needs Python 3. Can be run from any directory.

Output:

```
Scrambled 26 dialogues, version 1759262400 -> …/dialogues_content.bin (publish it with ZmAI_releaser.py)
```

The script exits with an error and writes nothing if the scrambling key is missing or
any dialogue file is invalid.

### Input and output

All under `!project/dialogues/`:

| File                    | Role                                        |
| ----------------------- | ------------------------------------------- |
| `content/voter_*.json`  | **input** — one dialogue per file           |
| `dialogues_content.bin` | **output** — scrambled content for the game |

### Configuration

`code/runtime_credentials.cfg` (gitignored; copy `runtime_credentials.example.cfg`):

```ini
[dialogues]
scrambler_key="<scramble-key>"
```

Changing the scrambling key means rescrambling **and** re-exporting.

### Publishing new dialogues without a new build

The game downloads the dialogues of the chosen theme by itself, at launch and when the theme changes. It reads them from branches on GitHub that hold nothing else:

| Branch           | Read by                     |
| ---------------- | --------------------------- |
| `dialogues-test` | debug builds and the editor |
| `dialogues-live` | released builds             |

Both hold the same files, at the root of the branch:

| File on the branch                    | In `!project/dialogues/`              | Theme        |
| ------------------------------------- | ------------------------------------- | ------------ |
| `dialogues_content.bin`               | `dialogues_content.bin`               | 6 (default)  |
| `themes/theme-N/dialogues_content.bin` | `themes/theme-N/dialogues_content.bin` | 1-5 and 7-9 |

Never merge these branches with any other branch, and never commit to them by hand: `ZmAI_releaser.py` creates and updates them.

Run it on `develop`, from `code/`:

```bash
cd '!project/dialogues'
python3 ZmAI_releaser.py                # one new dialogue per stop and personality, to dialogues-test
python3 ZmAI_releaser.py --per-pair 2   # two per stop and personality
python3 ZmAI_releaser.py --per-pair 0   # no new ones, only publish edited or already committed dialogues
python3 ZmAI_releaser.py --fast         # shorter pauses between ZmAI requests
python3 ZmAI_releaser.py --live         # after testing in a debug build, dialogues-test to dialogues-live
```

Without `--live`, it:

1. Runs `ZmAI_updater.py`, unless `--per-pair 0` is given.
2. Lists the new and changed dialogues and asks `[y/N]`. Any answer but `y` stops it, and the dialogues stay in `content/`; continue later with `--per-pair 0`.
3. Asks for the commit message.
4. Runs `scramble_dialogues.py` and copies the result to the themes that have no dialogues of their own.
5. Commits only the dialogue files, pushes the current branch, and publishes to `dialogues-test`.

With `--live`, it asks `[y/N]`, then:

1. Copies `dialogues-test` to `dialogues-live`.
2. If the default `dialogues_content.bin` differs from the one on `main`, commits only that file to `main` and pushes it. Versions 1.1.0 to 1.2.1 read it from there and know only the default dialogues, so changes to the dialogues of a single theme do not reach them.

Run `git pull` on the local `main` afterwards. If merging `develop` into `main` later reports a conflict on `dialogues_content.bin`, keep the `develop` version, on `main`:

```bash
git checkout --theirs '!project/dialogues/dialogues_content.bin'
git add '!project/dialogues/dialogues_content.bin'
```

The same by hand, without the script:

1. Update the `content/voter_*.json` files and run `scramble_dialogues.py`. It writes only the default `dialogues_content.bin`; copy it over the file of each theme that has no dialogues of its own.
2. Commit the changed files to `develop` and push it.
3. Publish them for testing, from `code/` on `develop`, and check them in a debug build:

   ```bash
   cd '!project/dialogues'
   DIALOGUES_TREE=$(printf '100644 blob %s\tdialogues_content.bin\n040000 tree %s\tthemes\n' "$(git rev-parse HEAD:./dialogues_content.bin)" "$(git rev-parse HEAD:./themes)" | git mktree) &&
   DIALOGUES_COMMIT=$(git commit-tree "$DIALOGUES_TREE" -m 'Dialogues') &&
   git push --force origin "$DIALOGUES_COMMIT":refs/heads/dialogues-test
   ```

4. Publish the tested files to the players:

   ```bash
   git fetch origin
   git push --force origin origin/dialogues-test:refs/heads/dialogues-live
   ```

5. Push the default `dialogues_content.bin` to `main` too, for the versions released before these branches.

- Only committed files are published.
- The game ignores a file with an older version than the one it has.
- Create both branches before the first release that reads them. Until then the game uses its built-in dialogues, and for theme 6 also tries `https://raw.githubusercontent.com/zeljko-vulovic/glasalica/main/dialogues.bin`. That repository stays online until the players of the oldest builds, which read only from it, have updated.

---

## 2. Dialogue updating — `ZmAI_updater.py`

### Usage

```bash
cd '!project/dialogues'
./ZmAI_updater.py                # one new dialogue per stop and personality (12)
./ZmAI_updater.py --per-pair 2   # two per stop and personality (24)
```

Needs Python 3 and network access. A default run takes about 25–30 minutes.
Run `ZmAI_releaser.py --per-pair 0` afterwards so the game gets the new dialogues (see Section 1).

Output:

```
Lamp / angry
  drafted: <opening line of the new dialogue>
…
Added voter_lamp_dialog_angry_04.json
…
Negative points scale of the new dialogues: 0.85
Projected average run (75% accuracy): 2,000,000
Projected theoretical maximum: 6,500,000
```

The script only adds files. Existing dialogues are never changed or deleted.

### How it works

The script goes through the election stops in order — `Lamp`, `ID`, `List`,
`Spray`, `Ballot`, `Booth` — and, for each stop, through both personalities,
`angry` and `polite`. For every stop and personality pair it asks ZmAI
(`zmai.crta.rs`) for one new dialogue in two stages, in the same ZmAI thread.

Everything sent to ZmAI is worded in two markdown files, so it can be changed
without touching the script: the rules in `ZmAI_dialogues.md` and the requests,
tones, level ladder and correction message in `ZmAI_prompts.md`. The script only
fills in their `$placeholders`.

**Stage 1 — writing.** ZmAI gets the `Upit za dijalog` request from
`ZmAI_prompts.md`, filled with:

- the rules from `ZmAI_dialogues.md`, section `# Deo 1: Pravila za prompt`
- the stop's title and text from `info_texts.json`
- the existing dialogues of that stop and personality, as samples of tone,
  style and approach
- the opening lines of all dialogues of that stop, as scenarios already covered
- matching paragraphs from the Crta Q&A articles (`https://crta.rs/kategorija/q_a/`),
  if any are cached

ZmAI answers with the dialogue JSON, with every score set to 0. The answer is
checked: every node needs `text` and a `LEFT`/`RIGHT` `speaker`, no `[ANG]`/`[POL]`
tags, every choice needs `text`, `explanation` and `score`, every `next` must
exist and no node may be reached twice. If the check fails, ZmAI gets one
correction request; a second failure skips the pair. A dialogue whose opening
line is too close to an existing one (over 75% similar) is skipped too.

**Stage 2 — points.** ZmAI rates every answer on the level ladder from
`ZmAI_prompts.md` (`Nivoi odgovora`), and the script
turns levels into points:

| Level   | Meaning                                        | Points            |
| ------- | ---------------------------------------------- | ----------------- |
| 10      | best answer                                    | 131,000           |
| 8, 5, 3 | correct, but less complete                     | 105,000 … 39,000  |
| −1 … −6 | wrong; the bigger the transgression, the lower | −13,000 … −79,000 |

Every choice node needs at least one correct answer and every dialogue at least
one wrong one. One level is 13,100 points, the same scale as the existing
content. The negative points of the new dialogues are then scaled (between
×0.5 and ×2) so the whole pool keeps the run targets:

- average player (75% correct answers): about **2,000,000** points per run
- theoretical maximum: **6,500,000** points per run

The run lengths behind these targets (about 49.6 answers in a maximum run, 22.3
in an average one) are measured once from the current content and frozen in
`.updater_cache/calibration.json`. Delete that file to measure again.

**Publishing.** Each finished dialogue is first saved as a draft in
`.updater_cache/drafts/`. At the end of the run — also after an error, a block
or Ctrl+C — the drafts are scored, checked again and written to `content/` under
the next free number, e.g. `voter_list_dialog_angry_06.json`.

### Not getting blocked

| Server  | Pause between requests | Requests per run |
| ------- | ---------------------- | ---------------- |
| ZmAI    | 40–60 s (random)       | 40               |
| crta.rs | 12–20 s (random)       | 40               |

- On `429` or `5xx` the script waits 2 minutes, then 4 minutes; the third failure
  stops the run.
- On `403` the script stops asking that server for the rest of the run.
- When the request limit is reached, the run stops and publishes what it has.
- crta.rs `robots.txt` is read first and respected.

### Crta sources

crta.rs is behind Cloudflare and usually answers scripted requests with `403`.
The script does not try to get around it: it stops crawling and uses the cache
instead. To give ZmAI Crta material anyway, open the Q&A articles about the
voting process in a browser, save them as `.html` and put them in
`.updater_cache/crta/`. Without any cached pages ZmAI writes from its own Crta
knowledge.

Only articles matching a stop's topic are used (e.g. lamp: UV lampa,
skeniranje; spray: sprej, prskanje; ballot: glasački listić). The article listing is cached for 7 days.

### Files

All under `!project/dialogues/`:

| File                              | Role                                            |
| --------------------------------- | ----------------------------------------------- |
| `ZmAI_dialogues.md`               | **input** — prompt rules (`Deo 1`)              |
| `ZmAI_prompts.md`                 | **input** — requests, tones, levels to ZmAI     |
| `info_texts.json`                 | **input** — the election stops                  |
| `content/voter_*.json`            | **input and output** — samples; new files added |
| `.updater_cache/crta/`            | cached Crta articles and listing                |
| `.updater_cache/drafts/`          | finished dialogues not yet published            |
| `.updater_cache/calibration.json` | frozen run-length calibration                   |

`.updater_cache/` is not in `.gitignore`.

---

## 3. Exporting — `export.sh`

### Usage

**Important: close the Godot editor first** — the script refuses to run while
the editor has the project open.

```bash
cd prod
./export.sh            # release: Android AAB + iOS Xcode project + web
./export.sh android    # release Android AAB only
./export.sh ios        # release iOS Xcode project only
./export.sh web        # release web build only
./export.sh debug      # debug Android AAB (no release keystore needed)
```

Output, in `!project/release/build/` (next to `blokadna-glasalica`):

| Target  | File                                                                     |
| ------- | ------------------------------------------------------------------------ |
| Android | `android/blokadna-glasalica.aab` (debug: `blokadna-glasalica-debug.aab`) |
| iOS     | `ios/blokadna-glasalica.xcodeproj` — archive and upload with Xcode       |
| Web     | `web/index.html` + files — must be served over HTTP                      |

Each target prints its output path, or the errors and `FAILED: <preset>` with
a non-zero exit.

Before a store release, every theme must be published to `themes-art-live`, as Section 4 "Themes" says: the Android and iOS builds leave out themes 1-5 and 7-9 and download them from there.

### Packaging the build

After a web export, zip the build for upload, from `prod/`:

```bash
cd ../../../release/build/web
zip -r -FS ../blokadna-glasalica-web.zip .
# -> !project/release/build/blokadna-glasalica-web.zip
```

### Requirements

- Godot at `/Applications/Godot.app` with 4.6 export templates
- Android Gradle template unpacked in `code/android/build/`
- The configuration files below

### Configuration

All in `code/` unless noted.

| File                                      | In git | What it holds                                       |
| ----------------------------------------- | ------ | --------------------------------------------------- |
| `export_presets.cfg`                      | no     | the `Android`, `iOS` and `Web` presets              |
| `export_credentials.cfg`                  | no     | keystore and provisioning secrets                   |
| `runtime_credentials.cfg`                 | no     | database and dialogue settings packed into the game |
| `project.godot`                           | yes    | `config/version`                                    |
| `!project/release/export_credentials.cfg` | —      | backup copy of `export_credentials.cfg`             |

#### `export_presets.cfg`

Preset names must stay `Android`, `iOS` and `Web`. Each preset:

- exports all resources and additionally includes
  `!project/dialogues/dialogues_content.bin, !project/dialogues/themes/*/dialogues_content.bin, runtime_credentials.cfg`
  (`include_filter`)
- Android: Gradle build, AAB, arm64 only, `package/unique_name`,
  `version/code`, `version/name`
- iOS: `application/bundle_identifier`, `application/version`,
  `application/short_version`
- Web: no threads, no extensions

**Every release** bump the versions together:

| Where           | Key                         | Rule                     |
| --------------- | --------------------------- | ------------------------ |
| Android preset  | `version/code`              | +1, must always increase |
| Android preset  | `version/name`              | e.g. `0.8.0`             |
| iOS preset      | `application/version`       | +1                       |
| iOS preset      | `application/short_version` | same as `version/name`   |
| `project.godot` | `config/version`            | same as `version/name`   |

The force update check reads `config/version` from `project.godot`, so it
must match the store versions above. If it stays lower, an up-to-date build is
blocked. To force players onto a release once it is live on both stores, set
`app/minimum_version` (a string, e.g. `"1.2.2"`) to that version in the
Realtime Database of both Firebase projects. Never set it higher than the
newest version available in either store.

#### `export_credentials.cfg`

```ini
[preset.0.options]
keystore/release="<path to release keystore>"
keystore/release_user="<alias>"
keystore/release_password="<password>"
```

The `[preset.1.options]` section holds the iOS provisioning profiles.

#### `runtime_credentials.cfg`

```ini
[database]
debug_release=true          ; true = release builds still use the development database
database_endpoint="https://<production-project-id>-default-rtdb.firebaseio.com"

[dialogues]
scrambler_key="<scramble-key>"
```

`export.sh` reports which database the build will use:

- `debug_release=false` → `== database: PRODUCTION` plus a reminder to lock
  the development database rules
- otherwise → `== database: development`

---

## 4. Art updates without a store release — `update_art.gd`

Players on Android and iOS get new art by tapping the art update button on the start screen. The game reads `art_manifest.json` and the pack it names from a branch on GitHub that holds nothing else; the web build gets new art when it is republished.

The game looks for new art once per launch, when the start screen opens. Only when there is new art, the button, a jumbled red 3, takes the place of the ballot box the next time the start screen opens, never while the player is looking at it; a tap on it or on the start button downloads the art, while the 3 assembles, a red ring shows the progress and АЖУРИРАЊЕ ГРАФИКЕ... shows under it. The music and zoom buttons are hidden as well. Once the 3 is whole, or after a failure, the ballot box and both buttons come back. After a failure the game looks again at the next launch. The button shows neither the download size nor a mobile data warning. A broken download continues where it stopped at the next tap. If the player starts the game while the art updates, the game waits for the update to finish or fail, then starts by itself. If the player has left the start screen, the result shows for a moment over the current screen.

| Branch     | Holds                                                      | Read by                       |
| ---------- | ---------------------------------------------------------- | ----------------------------- |
| `develop`  | the images and `!project/update_art/`, as the rest of the project | no build; `main` gets them with the next release |
| `art-test` | a copy of `!project/update_art/`                           | debug builds and the editor   |
| `art-live` | the same copy, once tested                                 | released builds               |

All art work stays on `develop`. Never merge `art-test` or `art-live` with any other branch, and never commit to them by hand: the commands below create and update them.

1. Replace the images under `!project/art/`, keeping their names, dimensions and layout.
2. Import and pack them with the commands above. Textures of the previous update are packed again, so list only the new changes.
3. Commit `art_manifest.json` and the new `art_pack_<version>.zip` together with the images to `develop` and push it.
4. Publish them for testing, from `code/` on `develop`, and check the art in a debug build on a phone:

   ```bash
   git push origin "$(git subtree split --prefix='!project/update_art')":refs/heads/art-test
   ```

5. Publish the tested files to the players:

   ```bash
   git fetch origin
   git push origin origin/art-test:refs/heads/art-live
   ```

- Pack with the same Godot version as the released game, otherwise the game rejects the art.
- Pack every art change before a store release too. The manifest in the build tells the game how new its built-in art is; without it a pack saved earlier would hide the newer art.
- Art changed on `develop` reaches players of released builds only once it is packed and published. Textures of the previous update are packed as they are now, so finish any of them being worked on first.
- Merge `develop` into `main` before a store release, so the build holds the published art and its manifest and does not offer that art again.
- Before the first release with the art update button, pack any one texture, publish it to both branches and only then export. Until a pack is published, the button never shows.
- A build rejects the whole update if it lists a texture that build lacks or has in another size, so packing a texture added or resized in a newer release ends art updates for older builds.
- The game rejects a pack that holds anything but the listed textures, so build it only with the script.
- The previous `.zip` can be deleted with the next update.

### Themes

The Android and iOS builds leave out the art of themes 1-5 and 7-9 (`exclude_filter` in `export_presets.cfg`); the web build keeps it. No build holds `!project/update_themes_art/`, so both folders can be committed to `develop` and merged into `main` without growing the store builds. A theme downloads the first time a game starts with it: the art update button assembles while its pack downloads, before the matrix rain, and a tap on it cancels the download. Without internet, after a failure or a cancel a notice says so and the game starts in theme 6, СТУДЕНТ. A cancelled or broken download continues where it stopped the next time. A downloaded theme stays on the device and gets no newer art.

| Branch            | Holds                                                     | Read by               |
| ----------------- | --------------------------------------------------------- | --------------------- |
| `develop`         | the images and `!project/update_themes_art/`              | no build              |
| `themes-art-test` | a copy of `!project/update_themes_art/`, a `theme-N` folder per theme | debug builds |
| `themes-art-live` | the same copy, once tested                                | released builds       |

All theme work is committed to `develop` only. The game never reads `develop` or `main`: a phone gets a theme only once the commands below copy the packs to `themes-art-test` and `themes-art-live`. Never merge those two branches with any other branch, and never commit to them by hand.

Whenever a theme's art changes, pack all themes and publish them, from `code/` on `develop`:

```bash
godot --headless --import .
for N in 1 2 3 4 5 7 8 9; do godot --headless --path . -s prod/update_art.gd -- --theme $N; done
git add '!project/update_themes_art'
git commit -m "[APP-17] Theme art packed"
git push origin develop
SPLIT=$(git subtree split --prefix='!project/update_themes_art')
git push origin $SPLIT:refs/heads/themes-art-test $SPLIT:refs/heads/themes-art-live
```

- Publish every theme to `themes-art-live` before the first store release that leaves the themes out; until then a theme can not be played on the phone.
- Pack with the same Godot version as the released game, otherwise the game rejects the theme.
- Themed pictures keep the names and dimensions of the default ones, otherwise the game rejects the theme.
- `update_art.gd` leaves themed pictures out of an art update, store builds would reject it as a whole.
- The previous `.zip` of a theme can be deleted with its next pack.

---

## 5. Start screen texts without a store release — `start_screen.json`

`!project/dialogues/start_screen.json` holds the notice on the start screen, the url under it, and the title and description of each theme. It is built into the game, and on Android and iOS the game downloads a newer one at every launch. The web build gets new texts only when it is republished.

| Branch              | Read by                     |
| ------------------- | --------------------------- |
| `start-screen-test` | debug builds and the editor |
| `start-screen-live` | released builds             |

Both hold only `start_screen.json`, at the root of the branch. Never merge them with any other branch, and never commit to them by hand: the commands below create and update them.

1. Edit `!project/dialogues/start_screen.json`. The game ignores the whole file if any of these is not met:
   - `notice`: not empty, at most 2 lines, each at most 1000 px wide on the start screen
   - `url`: starts with `https://`, one line, at most 1000 px wide
   - `themes`: exactly 9 entries in theme order, each with a non-empty `title` and `content`
2. Commit it to `develop` and push it.
3. Publish it for testing, from `code/` on `develop`, and check the start screen in a debug build:

   ```bash
   cd '!project/dialogues'
   START_SCREEN_TREE=$(printf '100644 blob %s\tstart_screen.json\n' "$(git rev-parse HEAD:./start_screen.json)" | git mktree) &&
   START_SCREEN_COMMIT=$(git commit-tree "$START_SCREEN_TREE" -m 'Start screen') &&
   git push --force origin "$START_SCREEN_COMMIT":refs/heads/start-screen-test
   ```

4. Publish the tested file to the players:

   ```bash
   git fetch origin
   git push --force origin origin/start-screen-test:refs/heads/start-screen-live
   ```

- Only the committed file is published.
- Create both branches before the first release that reads them. Until then the game shows its built-in texts.
