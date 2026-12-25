# Theme automation

Everything a CLI tool needs to produce a finished theme without manual copying. Collected from the work on themes 1 to 5 and 7 to 9.
Open theme: none, all eight are finished. `N` is the theme number, `SS` the session number. All paths start at `!project/art/themes/`.

## 1. Rules

- Originals are the images with the same names in `!project/art/`, outside `themes/`. They are the only measure for size, position, pose and direction. Never measure against another theme.
- Never change: the originals, other themes, game code. Never commit or push.
- A finished `theme-N/` holds exactly the 32 images the game reads, with their `.import` files: 31 directly in it and `portraits.png` in `portraits/`. `input/` and `output/` exist only while the theme is being worked on. No `fitted/`, no other folder.
- The user works with one folder per session: the command in `theme-sessions.md` collects every attachment, references included, in `theme-N/input/theme-N-session-SS/` and opens it. Never send the user to any other folder for attachments.
- The user saves results directly in `theme-N/output/`. Before changing one, copy it to `WORK/raw/`. Then replace it in `output/` with the corrected image.
- `WORK/` is only for the tool. The user never opens it.
- Never overwrite a raw result in `WORK/raw/`, except `portraits.png`, which grows by one row per session. Keep a copy of each version.
- Never delete an image before confirming byte for byte that an identical copy is kept.
- Never fill in a missing image with an original. List it as missing.
- Do not redraw an image that is already finished. Check `output/` and `WORK/raw/` first.
- Fix faults, do not only report them. Ask nothing between steps.
- Leave no temporary files or scripts in `themes/`. Keep the `.import` files of the finished images: the game and `prod/update_art.gd` need them. Delete those in `input/` and `output/`.

## 2. Folders

| Path | Content |
|---|---|
| `theme/theme-prompt.md`, `theme/theme-assets.md` | common documents, attached to every session |
| `theme/theme-N.md` | theme document, attached to every session |
| `theme/theme-N/SS-*.md` | complete prompt of one session, sent unchanged |
| `!project/art/`, outside `themes/` | the 32 originals, to which the theme is applied, `../` in the commands |
| `theme-N/`, `theme-N/portraits/` | the 32 finished images the game reads |
| `theme-N/input/theme-N-session-SS/` | only during the work: exact attachments of one session |
| `theme-N/output/` | only during the work: where the user saves results; after the check the corrected images, in final size, original names |
| `WORK/raw/` | the tool's copies of the raw generated images, original names |
| `WORK/fitted/` | the tool's images being corrected, in final size |

`WORK` is `~/Desktop/theme-N-work/`, outside the project. `portraits.png` is in `portraits/` everywhere except in an `input/` folder and `WORK/raw/`, where it is directly in the folder.

Themes 1-5 and 7-9 are finished: 32 images each, in final size, in this layout.

**Theme 6** is today, the default look. The game shows the originals for it, so it needs no sessions. `theme-6/source/` holds only symlinks to the originals.

## 3. Sessions

Attach the 3 documents and the images below, at most 10 files. Send the prompt file as the message. Use a new chat for every session.

| SS | Prompt | Redraw, from `!project/art/` | Reference, from `output/` | Files |
|---|---|---|---|---|
| 01 | `01-place` | background, room, door, door-right, plant | - | 8 |
| 02 | `02-hosts` | table1, table2, table_list, table_spray, table_ballot | - | 8 |
| 03 | `03-shared-things` | voting_table, voting_box, table3, table4, table5 | - | 8 |
| 04 | `04-visitors-men` | male-blue, -green, -indigo, -magenta, -red, -violet, -yellow | - | 10 |
| 05 | `05-visitors-women-long-hair` | female_blonde_ and female_brunette_ lilac, rose, wine `_skirt` | - | 9 |
| 06 | `06-visitors-worker-women-short-hair` | male-cap, female_shorthair_blonde_lilac_pants, female_shorthair_brunette_rose_pants | - | 6 |
| 07 | `07-faces-row-1` | portraits, from `!project/art/portraits/` | male-cap, -blue, -green, -indigo, -magenta, -red | 10 |
| 08 | `08-faces-row-2` | portraits, **from `output/portraits/`** | male-violet, male-yellow, female_blonde_ lilac, rose, wine `_skirt`, female_brunette_lilac_skirt | 10 |
| 09 | `09-faces-row-3` | portraits, **from `output/portraits/`** | female_brunette_ rose, wine `_skirt`, both female_shorthair, table1, table2 | 10 |
| 10 | `10-faces-row-4` | portraits, **from `output/portraits/`** | table_list, table_spray, table_ballot | 7 |

- 01-06 need nothing and can run in any order or at the same time. Only the faces wait: 07 needs 04 and 06. 08 needs 05 and 07. 09 needs 02, 05, 06 and 08. 10 needs 02 and 09.
- Tables in 02 and 03 match through "Fixed furniture" in `theme-N.md`, not through a reference image. This worked in theme 4: all eight tables matched.
- **Stop a face session, 07-10, until every reference in `output/` has passed section 9 and its session is ticked.** A fault in a figure is otherwise copied into the face. Never use the original instead. In theme 1 this gave two hosts' faces that did not match their figures. In theme 4 all ten sessions ran without a check in between, and 20 of 32 images needed repair at the end.
- After sessions 07-10, copy only the new row out of the result, cut exactly at the cell edges, into `output/portraits/portraits.png`. The other rows then cannot change or receive spilled pixels. Before each session, check which rows are already themed, and skip a session whose row is finished.

## 4. Collecting results

The generator returns names such as `Gemini_Generated_Image_<id>.png`, ` (1).png`, ` (2).png`, sometimes a `.jpeg`.

1. Match every image to its original by looking at it: subject, hair colour, clothing colour, direction. The number in the name is not reliable; the order differed from the prompt in session 03.
2. Rename to the original's name. Convert a `.jpeg` to PNG (background came back as JPEG in themes 1, 2, 4 and 7).
3. Compare checksums. In both themes a sheet was downloaded twice, and in theme 2 this hid that `female_blonde_lilac_skirt.png` was missing.
4. Count: every name under REDRAW must exist exactly once. Request only what is missing, in the same chat:

> `<file>` is missing. Return it now as one PNG, `<size>`: `<its line from the prompt>`, the same clothing style as the others, and every frame with the same pose and position as in the attached original.

When a script makes the requests itself, one request per redrawn image with its name fixed in advance removes steps 1-3. This was not tested; try it on one image first.

## 5. Sizes

The generator never returned the requested size.

| Image | Final | Returned |
|---|---|---|
| background | 3840x720, opaque | 4436x832, 4436x830 |
| room | 1280x720 | 2688x1512, 2560x1440 |
| door, door-right | 57x170 | 594x1770 |
| plant | 84x76 | 2112x1910, 1078x976 |
| table1, table_list, table_ballot | 151x140 | 1064x986 |
| table2, table_spray | 141x150 | 994x1058 |
| table3 | 141x116 | 1130x930 |
| table4 | 132x126 | 1050x1002 |
| table5 | 146x127 | 1098x956 |
| voting_box | 132x127 | 1044x1006 |
| voting_table | 179x158 | 1090x964 |
| 16 visitor sheets | 4056x880 | 4128x894 |
| portraits | 1200x800 | 2400x1600, 2496x1664 |

Scaling that worked:
- Scale the whole canvas to the final size in one step. Never crop, trim or pad it.
- Average pixels (Pillow `Image.BOX`) with premultiplied alpha.
- Then make alpha hard, 0 or 255. Cut-off 0.5; room 0.35; plant 0.4; portraits 0.35. A higher cut-off gave dotted outlines on room and portraits. Clear the colour of transparent pixels.
- Portraits: remove stray pixels around the faces and fill see-through holes under the chin.

Pillow is not installed on this machine: use a temporary virtual environment outside the project. ImageMagick (`magick`) is installed.

## 6. Position

Compare visible pixels with the original.

| Image | Must match | Tolerance |
|---|---|---|
| Tables, hosts, voting box, plant | floor contact points, table top height, overall height | 1 px |
| Doors | outline, hinge side | 1 px |
| room | wall corners, floor edges, door size, handle side, window; window glass transparent as in the original | 1 px |
| background | roads, road edges, hedges, field, goal, ball, pole | 2 px |
| Visitor sheets | per frame: feet line, body centre, height, direction, step | 2 px |
| portraits | head height, eye line, shoulder line; shoulders reach the cell bottom | 2 px |

Correct small differences by moving or evenly scaling, without cutting anything off.

Not faults: a taller hat, wider cloak, stool without a backrest, narrower plant, differently shaped table feet, objects the theme document adds to the surroundings.

## 7. Visitor sheets

39 columns x 5 rows, one frame is 104x176. Rows and frames below are counted from 1.

| Row | Shows | Frames |
|---|---|---|
| 1 | walks down-left, face visible | 38 |
| 2 | walks up-right, back visible | 39 |
| 3 | walks down-right, face visible | 38 |
| 4 | walks up-left, back visible | 39 |
| 5 | stands: 1 up-left and 2 up-right from behind, 3 down-right and 4 down-left from the front | 4 |

`male-cap.png` has 39 frames in rows 1-4. Frames empty in the original stay empty. Nothing crosses into another frame.

**The generator often draws people facing the wrong way.** Check the direction of every frame, not samples:

| Sheets | Faults found |
|---|---|
| Men, theme 1 | row 3 mostly from behind in all except red; row 5 frames 1-2 from the front in all |
| Men, theme 2 | row 5: frames 1 and 2 in blue, red, yellow; frame 2 in indigo, violet; frame 4 in green |
| Long-haired women, theme 1 | a few frames in rows 3 and 5 of three sheets |
| Long-haired women, theme 2 | rows 3, 4 and 5 mostly wrong |
| Short-haired women, theme 1 | row 5 |
| male-cap, theme 1 | followed male-blue's walk instead of its own, up to 10 px off |
| Session 06, theme 2 | none |
| All 16 sheets, themes 4, 5 and 7 | none: the direction table in the prompts works, keep it |

Repair from the theme's own correct frames, never from originals:
- Rows 1 and 3 mirror each other, and so do rows 2 and 4. Rebuild a wrong row by mirroring its correct partner frame by frame.
- Offsets for the **long-haired women**, measured on the originals, so they hold in every theme (x right, y down):

| Target | Built from | Move x, y |
|---|---|---|
| row 3, frame c | row 1, frame c, mirrored | 3, 0 |
| row 4, frame c | row 2, frame c, mirrored | -2, -3 |
| row 5, frame 1 | row 2, frame 3, mirrored | 3, 1 |
| row 5, frame 2 | row 2, frame 3 | 8, 1 |
| row 5, frame 3 | row 1, frame 3, mirrored | 1, 3 |
| row 5, frame 4 | row 1, frame 2 | 0, 3 |

- The offsets for rows 3 and 4 also hold for the seven men, and the whole table holds for the short-haired women (measured in theme 7). The men's row 5 has its own pose: frame 3 = frame 4, mirrored, moved 2, 0, and the other way round.
- In `male-cap` the mirrored rows are 19 frames apart in the walk and match only roughly. Keep his own rows and repair them in place.
- The seven men share the same poses, and so do the six long-haired women. A frame can be taken from another one of the group and recoloured, keeping the person's own head.

Also check that a person wears the same in all frames:
- Belt pouches appear and disappear between frames or directions.
- Sleeves turn bare or pale in some frames.
- Black hair gets a blue tint.
- Heads of the front standing frames differ from the walking heads.
- Glasses, dark rings or an eye patch appear on men without glasses (theme 4: blue, green, magenta, yellow).
- A frame is empty although the original has a figure (theme 4: male-magenta, row 1, frame 38). The game plays it, so the person blinks. Compare filled and empty frames of every sheet with the original.
- An apron turns into trousers and back (theme 4: male-cap, rows 1 and 3).
- A scarf or collar is missing from behind (theme 4: all six long-haired women).
- Hands turn pink or red from behind (theme 4: wine sheets, row 4).
- Glasses came back although the prompt forbids them (theme 5: yellow in nearly all front frames, also green, blue, red).
- The worker's sleeves end at the elbow although section 5 says long (theme 5).
- The neckline changes between frames (theme 5: long-haired women, row 3).
- Empty frames again (theme 7: row 1, frame 38 in magenta, red and yellow; row 3, frame 38 in magenta).
- Glasses again (theme 7: blue in most front frames, single frames of green, indigo, violet and yellow).
- The worker's sleeves end at the elbow again, his face is blank, and his collar is missing in row 3 (theme 7).
- Lilac and rose sleeves pale from the elbow down again, bare forearm in the standing frames of all eight women, wide dark panel instead of a button strip, blank faces in row 3 (theme 7).
- Shoes come back light or reddish, and tights end above the ankle with skin below (theme 7).
- Empty frames again (theme 8: rows 1 and 3, frame 38 in female_shorthair_blonde_lilac_pants).
- Sunglasses on yellow in all front frames, his black hair brown in row 3, faces that change from frame to frame on violet (theme 8).
- Skirts of different length: mini or knee length on four of the six long-haired women, and their long shirts ending at the hip (theme 8).
- The worker's sleeves end at the elbow again and his face is blank (theme 8).
- Sunglasses on yellow and glasses on violet and magenta again, a beard on blue that comes and goes (theme 9).
- Closed coats come back open, with a wide gold collar, on violet, magenta and all eight women; the gold hem is missing in front on some sheets (theme 9).
- Skirts and coats of the six long-haired women too short again, the worker's sleeves end at the elbow again, his boots brown (theme 9).

Repairs that worked in themes 4 and 7:
- **Faces of a man:** take his one clean head from row 1 and put it in every frame of rows 1 and 3 and frames 3 and 4 of row 5, mirrored where he looks right. Place it by the top and middle of the old head, and remove leftovers of the old chin.
- **Rows 3 and 4 of men and women:** repair only rows 1 and 2, then build 3 and 4 from them with the offsets above. Collar, button strip, head and sleeves are then equal in all rows.
- **Any bare or pale sleeve, the worker's included:** the originals have bare forearms in one flat skin colour, so they give the exact arm in every frame. Follow that arm from its upper end: the last 10 px are the hand, everything before them is sleeve. Paint the sleeve in the colour of the top and keep the dark outline.
- **Pale sleeves, long hair:** rebuild the sheet from the wine red woman with the same hair, recolouring only her jacket. Wine red separates cleanly from skin; rose and lilac do not.
- **Pale sleeves, short hair:** row 2, frame c = row 4, frame c, mirrored, moved -2, 3.
- **Empty frame:** the same frame of another man, clothing recoloured, own head.
- **Scarf from behind:** draw it as one V from shoulder to shoulder, its point 7 px under the hair, hair in front. Copying it from the short-haired women leaves loose white strips.
- **Feet of female_blonde_lilac_skirt:** in the original, rows 1 and 3, frames 11 to 15, the shoe is cut off and its sole lies in the frame below. A whole shoe there ends 3-5 px lower than the original and is correct.
- **One clean head for a whole sheet (theme 8, all sheets):** the heads of the originals keep their shape in every frame of a row. Match the original's hair area of the clean frame to that of each frame, and move the head by the same amount.
- **Six long-haired women at once (theme 8):** repair rows 1 and 2 of the best sheet, build rows 3 to 5 with the offsets above, then recolour only the top for the other colours and put the blonde head on for the blonde women.
- **Shirt too short (theme 8):** recolour the upper part of the skirt as shirt, keep its folds, and move the hem band down.
- **Coat open or with a wrong collar (theme 9):** take rows 1 and 3 and frames 3 and 4 of row 5 from a man whose coat is right, recolour coat and trousers, own head. Green separates best from skin, gold and trousers.
- **Coat and skirt too short (theme 9):** close the front in the colour of the coat, repeat the coat's pixels above the old hem downwards column by column, and draw the hem band at the new end. Stretch the skirt below it, both shoes stay in front.
- **Apron:** draw it from waist to knee over both thighs, hands stay in front.

`female_blonde_lilac_skirt.png`: the original has shoe pieces spilling into the top of the frames below. Ignore them when measuring, and do not copy them.

## 8. Other known faults

| Image | Fault | Repair used |
|---|---|---|
| room | door handle on the wrong side (both themes), door leaf too small | mirror and enlarge the door leaf to the original outline |
| background | road kerbs 4-10 px off, goal in the wrong place or shape, hedge moved or too short, pole missing | move the parts, redraw the goal on the original's lines |
| table2, table_spray | a second chair added | remove it |
| table3, table4, table5 | wood or stool differs from table1, corners and legs off, papers moved | recolour to table1, correct the corners, extend the legs, move the papers back |
| door | slopes the same way as door-right (theme 4) | replace it with door-right mirrored |
| door, door-right, room | handle 13-15 px too low (theme 4) | move the handle, fill the old place from the neighbouring panel |
| door, door-right | both slope the same way, extra frame on door, handles 8 px too high and 7 px too low (theme 8) | plain leaf from door-right, each column fitted to the original outline, handle in the place of the original, then mirror it |
| background | dark red mark in the goal net (theme 8) | cover it with the net beside it |
| portraits | bare arms on green and red, each row spills one line into the next (theme 8) | paint the sleeves, cut at the cell edge |
| door, door-right | handle on the hinge side and 10 px too high, thick light strip on the wrong side, door with an extra frame (theme 7) | rebuild door-right with a plain leaf and the handle in the place of the original, then mirror it for door |
| table2, table_spray | blue label on the bottle (theme 7) | cover it with the colour of the glass |
| room | writing-like marks on the sign and posters (theme 4) | cover them with the paper colour |
| background | paved strips along both roads turned into grass (theme 4) | fill them with the paving of the paved area, moved by whole slabs |
| door | same outline and slope as door-right (theme 9) | door-right mirrored |
| room | floor slabs larger than the original grid, small motifs on the posters (theme 9) | redraw the joints along the tile edges of the original, cover the motifs |
| background | arc in the corner of the sports field (theme 9) | cover it with the grass beside it |
| table_spray | writing-like marks on the paper, shirt greyer than in the portrait (theme 9) | paint the paper evenly, recolour the shirt |
| portraits | clothing colour differs from the figure, one eye without a pupil, dark-haired host grey (theme 4) | recolour to the figure, add the pupil |
| portraits | male-blue's top nearly black, worker's overalls navy although blue on the figure (theme 7) | recolour to the figure |
| portraits | host faces with other hair, beard or clothes than at the table; worker with another cap than his figure | match the finished full figure |

## 9. Check after every session

The generator does not follow every written line and does not notice its own faults. In theme 3 it returned faults that its prompt ruled out in plain words, including the check at the end. So the prompt lowers the number of faults, and this check catches the rest. **Never accept an image because the prompt was correct.**

Right after each session, before any session that uses its images:

1. Take the new images from `output/`, copy them to `WORK/raw/`, and scale them into `WORK/fitted/` (section 5).
2. Measure against the originals (section 6) and look at every image, every frame of the sheets, at least 3x enlarged.
3. Go through the list below. Each line is a fault that really came back.
4. For a failed image, use the exact repair by script where the list has one. Otherwise request that one image again, once, in the same chat, with the message below. If it fails again, repair it by script from the theme's own images.
   In theme 7 all ten sessions ran without a check, and the raw images went straight into the game folder: wrong size, `background.jpeg` and a loose `portraits.png` in it, and the `.import` files deleted.
5. Put each image that passes into `output/`, portraits into `output/portraits/`, and remove the loose raw `output/portraits.png` once its copy in `WORK/raw/` is confirmed.
6. A session is finished only when all its images pass. Tick it in `theme-sessions.md` and give the user the command for the next session.

| Session | Check | Exact repair |
|---|---|---|
| 01 | `door.png`: handle beside the thick edge strip, x 36-50, y 86-95 | move the handle, restore the wood |
| 01 | `door.png` high on the left, `door-right.png` high on the right | keep the one with the right slope and handle, replace the other with its mirror image: the originals are exact mirror images |
| 01 | handle height: centre y 90 in the doors, y 336 in the room | move the handle |
| 01 | sign and posters without writing-like marks | cover with the paper colour |
| 01 | paved strips along both roads, positions in `01-place.md` of theme 5 | fill with the paving |
| 01 | room: handle left, door inside x 144-210, y 230-423, board empty, no text, panes transparent | paint the board evenly, clear the panes |
| 01 | background: path around the sports field, goal as a box with vertical posts, pole, ball, both hedges, road edges | - |
| 01 | plant: no original leaves left, not taller | - |
| 02, 03 | number of chairs, table corners, papers, leg length, same wood, nothing added | sections 7 and 8 |
| 04-06 | no frame empty that is filled in the original | section 7 |
| 04-06 | no glasses or dark rings, hands in skin tone, clothing complete from behind, apron or overalls equal in all frames | section 7 |
| 04-06 | direction of every frame | mirror the partner row (section 7) |
| 04-06 | neckline, sleeve colour, hair and facial hair equal in all rows | take the head or part from the person's own correct frames |
| 04-06 | feet within 2 px in every frame | move the frame |
| 07-10 | clothing and sleeve colour equal to the figure, no holes, no stray pixels | fill holes, delete stray pixels |
| 07-10 | both pupils, hair and beard colour equal to the figure | recolour, add the pupil |
| 07-10 | nothing in the first pixel lines of the row below | cut at the cell edge |
| 08-10 | rows of earlier sessions still themed (theme 5: session 10 returned rows 1-3 as the originals) | take the lost rows from the newest attachment or raw copy that has them |

Message for a repeated request:

> `<file>` has this fault: `<what is wrong, where, in which rows and frames>`. It must be: `<the line from the prompt, with its positions>`. Take the attached original for pose and position and your last image for the look. Correct only this fault, change nothing else, and return the whole image.

**Prompts:** theme 5 contains all faults of themes 1-4 as positions, counts and checks. Its theme document fixes one outfit per person (section 5) and no longer asks for things that change an outline or invite a fault: the board is empty, the clock may have hands, no tools or lamps are added. Theme 4 tested the earlier version: directions, tables, goal, pole, hedges, empty board and window came back right; the faults marked theme 4 were not yet in it. For a new theme, copy the prompts of theme 5, replace the theme number and write sections 5 and 6 of its theme document first.

**After each theme:** add every new fault to this list and to the prompts of the themes still open, before starting the next theme.

## 10. Run for one theme

1. Check that all 32 originals are in `!project/art/`, and create `theme-N/output/portraits/` (section 2).
2. Run sessions 01-06 in any order or at the same time, then 07-10 in order (section 3). After each: collect, name, count (section 4), then scale, check and repair (section 9). Go on to a session that needs these images only when they pass.
3. Confirm that every image is in `output/` in its final size (sections 5 and 6).
4. Repair what is still open (sections 7-9).
5. Check all 32 images: name, exact size, PNG, transparency, empty frames, position of every frame and face. Lay each result half transparent over its original and look at it, all rows of the sheets.
6. Confirm that `output/` holds exactly the 32 checked images, with `portraits.png` in `portraits/`.
7. Move the 32 images from `output/` to `theme-N/`, `portraits.png` to `theme-N/portraits/`, over the old ones. Keep the `.import` files that are already there.
8. Delete `input/` and `output/` with everything in them. `prod/update_art.gd` packs every imported image below `theme-N/`, and the web build keeps the themes, so forgotten images would reach the players.
9. Run `godot --headless --import .` from `code/`, so that the changed images are imported.
10. Move `WORK/` to the Trash once all 32 images are final. Keep it while any image is missing or wrong.

The game reads the images from `theme-N/` by itself. The Android and iOS builds leave the themes out and download them, so a changed theme must also be packed and published by the user: "Themes" in Section 4 of `README.md`.

Final report, short: how many of 32 are finished, what is still wrong, what is missing, what the user must do.

## 11. Image generation from the command line

- Themes 1 and 2 were made in the Gemini web app. The installed Gemini CLI (0.38.2) is signed in with a Google account and has no image tool configured.
- The official extension `gemini-cli-extensions/nanobanana` adds image generation and editing. It needs a Gemini API key.
- Not confirmed: whether it accepts up to 7 images and 3 documents in one request. If not, call the Gemini API directly from a script.
- The API works with fixed aspect ratios. The sheets are 4.61:1 and the background is 5.33:1; the listed wide ratios are 4:1 and 8:1. Test how these two come back before running a whole theme.
- Not confirmed: whether the API returns transparent backgrounds as the web app's downloads have.
- First test, with any theme: `male-blue.png` from session 04, then `background.png` from session 01, both saved outside the project. Continue only if grid, transparency and proportions survive.
