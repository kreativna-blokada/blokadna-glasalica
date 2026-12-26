# Theme sessions

One theme = 10 sessions. Each session gets at most 10 files: 3 documents and up to 7 images.

## How to run a session

1. Pick a theme and any open session in Progress. Sessions 1-6 need nothing and can run in any order or at the same time. Only the faces, 7-10, wait for the sessions under Needs.
2. Run the command of that session (Commands, below). It puts all attachments in one folder, opens it and copies the prompt.
3. In a new chat, attach everything from the opened folder, paste, and send.
4. Save the returned images in `theme-N/output/`. Create the folder if it is missing.
5. Tell Claude Code: `Check theme N session SS`. It follows section 9 of `themes-automation.md`: scales, checks and repairs the images, ticks the session and gives you the next command, or gives you the message for a repeated request.

## Progress

| # | Session | Files | Needs | Theme 1 | Theme 2 | Theme 3 | Theme 4 | Theme 5 | Theme 7 | Theme 8 | Theme 9 |
|---|---|---|---|---|---|---|---|---|---|---|---|
| 1 | Place | 8 | - | [x] | [x] | [x] | [x] | [x] | [x] | [x] | [x] |
| 2 | Hosts at work tables | 8 | - | [x] | [x] | [x] | [x] | [x] | [x] | [x] | [x] |
| 3 | Shared things and empty tables | 8 | - | [x] | [x] | [x] | [x] | [x] | [x] | [x] | [x] |
| 4 | Visitors: men | 10 | - | [x] | [x] | [x] | [x] | [x] | [x] | [x] | [x] |
| 5 | Visitors: women with long hair | 9 | - | [x] | [x] | [x] | [x] | [x] | [x] | [x] | [x] |
| 6 | Visitors: worker and women with short hair | 6 | - | [x] | [x] | [x] | [x] | [x] | [x] | [x] | [x] |
| 7 | Faces: row 1 | 10 | 4, 6 | [x] | [x] | [x] | [x] | [x] | [x] | [x] | [x] |
| 8 | Faces: row 2 | 10 | 4, 5, 7 | [x] | [x] | [x] | [x] | [x] | [x] | [x] | [x] |
| 9 | Faces: row 3 | 10 | 2, 5, 6, 8 | [x] | [x] | [x] | [x] | [x] | [x] | [x] | [x] |
| 10 | Faces: row 4 | 7 | 2, 9 | [x] | [x] | [x] | [x] | [x] | [x] | [x] | [x] |

- All eight themes are finished. Their images are directly in `theme-N/`, with `portraits.png` in `theme-N/portraits/`.
- Theme 6 is today, the default look, and needs no sessions.
- The sessions are needed again only to redo an image or to make a new theme.

## Commands

Written for theme 4. For another theme change only `N=4`. If a needed image is missing, the command stops and the folder does not open. `../` is `!project/art/`, the folder of the originals.

To redo a face session, 07-10, of a finished theme, change every `theme-$N/output/` in its command to `theme-$N/`: the finished images are there. Do not change it for an image that was just redone and is still in `output/`.

**Session 01**

```
cd '/Users/zeljkov/Desktop/workspace/Blokadna Igrica/!project/blokadna-glasalica/code/!project/art/themes' && \
N=4 && D=theme-$N/input/theme-$N-session-01 && mkdir -p $D && \
cp theme/theme-prompt.md theme/theme-assets.md theme/theme-$N.md \
   ../{background,room,door,door-right,plant}.png $D/ && \
pbcopy < theme/theme-$N/01-place.md && open $D
```

**Session 02**

```
cd '/Users/zeljkov/Desktop/workspace/Blokadna Igrica/!project/blokadna-glasalica/code/!project/art/themes' && \
N=4 && D=theme-$N/input/theme-$N-session-02 && mkdir -p $D && \
cp theme/theme-prompt.md theme/theme-assets.md theme/theme-$N.md \
   ../{table1,table2,table_list,table_spray,table_ballot}.png $D/ && \
pbcopy < theme/theme-$N/02-hosts.md && open $D
```

**Session 03**

```
cd '/Users/zeljkov/Desktop/workspace/Blokadna Igrica/!project/blokadna-glasalica/code/!project/art/themes' && \
N=4 && D=theme-$N/input/theme-$N-session-03 && mkdir -p $D && \
cp theme/theme-prompt.md theme/theme-assets.md theme/theme-$N.md \
   ../{voting_table,voting_box,table3,table4,table5}.png $D/ && \
pbcopy < theme/theme-$N/03-shared-things.md && open $D
```

**Session 04**

```
cd '/Users/zeljkov/Desktop/workspace/Blokadna Igrica/!project/blokadna-glasalica/code/!project/art/themes' && \
N=4 && D=theme-$N/input/theme-$N-session-04 && mkdir -p $D && \
cp theme/theme-prompt.md theme/theme-assets.md theme/theme-$N.md \
   ../male-{blue,green,indigo,magenta,red,violet,yellow}.png $D/ && \
pbcopy < theme/theme-$N/04-visitors-men.md && open $D
```

**Session 05**

```
cd '/Users/zeljkov/Desktop/workspace/Blokadna Igrica/!project/blokadna-glasalica/code/!project/art/themes' && \
N=4 && D=theme-$N/input/theme-$N-session-05 && mkdir -p $D && \
cp theme/theme-prompt.md theme/theme-assets.md theme/theme-$N.md \
   ../female_{blonde,brunette}_{lilac,rose,wine}_skirt.png $D/ && \
pbcopy < theme/theme-$N/05-visitors-women-long-hair.md && open $D
```

**Session 06**

```
cd '/Users/zeljkov/Desktop/workspace/Blokadna Igrica/!project/blokadna-glasalica/code/!project/art/themes' && \
N=4 && D=theme-$N/input/theme-$N-session-06 && mkdir -p $D && \
cp theme/theme-prompt.md theme/theme-assets.md theme/theme-$N.md \
   ../{male-cap,female_shorthair_blonde_lilac_pants,female_shorthair_brunette_rose_pants}.png $D/ && \
pbcopy < theme/theme-$N/06-visitors-worker-women-short-hair.md && open $D
```

**Session 07**

```
cd '/Users/zeljkov/Desktop/workspace/Blokadna Igrica/!project/blokadna-glasalica/code/!project/art/themes' && \
N=4 && D=theme-$N/input/theme-$N-session-07 && mkdir -p $D && \
cp theme/theme-prompt.md theme/theme-assets.md theme/theme-$N.md \
   ../portraits/portraits.png theme-$N/output/male-{cap,blue,green,indigo,magenta,red}.png $D/ && \
pbcopy < theme/theme-$N/07-faces-row-1.md && open $D
```

**Session 08**

```
cd '/Users/zeljkov/Desktop/workspace/Blokadna Igrica/!project/blokadna-glasalica/code/!project/art/themes' && \
N=4 && D=theme-$N/input/theme-$N-session-08 && mkdir -p $D && \
cp theme/theme-prompt.md theme/theme-assets.md theme/theme-$N.md \
   theme-$N/output/portraits/portraits.png theme-$N/output/{male-violet,male-yellow,female_blonde_lilac_skirt,female_blonde_rose_skirt,female_blonde_wine_skirt,female_brunette_lilac_skirt}.png $D/ && \
pbcopy < theme/theme-$N/08-faces-row-2.md && open $D
```

**Session 09**

```
cd '/Users/zeljkov/Desktop/workspace/Blokadna Igrica/!project/blokadna-glasalica/code/!project/art/themes' && \
N=4 && D=theme-$N/input/theme-$N-session-09 && mkdir -p $D && \
cp theme/theme-prompt.md theme/theme-assets.md theme/theme-$N.md \
   theme-$N/output/portraits/portraits.png theme-$N/output/{female_brunette_rose_skirt,female_brunette_wine_skirt,female_shorthair_blonde_lilac_pants,female_shorthair_brunette_rose_pants,table1,table2}.png $D/ && \
pbcopy < theme/theme-$N/09-faces-row-3.md && open $D
```

**Session 10**

```
cd '/Users/zeljkov/Desktop/workspace/Blokadna Igrica/!project/blokadna-glasalica/code/!project/art/themes' && \
N=4 && D=theme-$N/input/theme-$N-session-10 && mkdir -p $D && \
cp theme/theme-prompt.md theme/theme-assets.md theme/theme-$N.md \
   theme-$N/output/portraits/portraits.png theme-$N/output/{table_list,table_spray,table_ballot}.png $D/ && \
pbcopy < theme/theme-$N/10-faces-row-4.md && open $D
```
