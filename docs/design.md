# PracticeKit design

This is the agreed design for PracticeKit's interface, practice method and
journal data. It was worked out over seven rounds of clickable mockups
(December 2026). The mockups live on the maintainer's private design canvas;
this document is the source of truth, and the canvas is only a picture of it.

Read this before building a screen. Where this document and the code
disagree, fix one of them in the same change.

## Principles

- **Apple's Human Interface Guidelines first.** A standard Mac window: a
  sidebar, a toolbar with Back and Forward, a Settings window (⌘,), every
  command in the menu bar with its shortcut.
- **One app, consistent everywhere.** The window, sidebar, buttons, sliders,
  focus rings and type are the same on every screen. One accent color (blue)
  marks actions and selection. Some sections keep their own palette for
  surfaces and data: the journal and import use green marks, the fretboard
  and rig use a darker "stage" look.
- **Type:** New York, Apple's serif, only for a screen's own title: a
  page's, a pane's within one (the song in the player, a key or mode in
  Learn) and a window's that isn't a page (the Review window). Every
  sheet, alert, popover, menu, Settings, the sidebar and the toolbar are
  the system font, a sheet's title included, as the Mac's own dialogs
  are: one look per role tells you whether you are on a page or in a
  dialog over it. All other text uses the system's text styles; a fixed
  size only for text drawn inside a figure (fret numbers, a chord box's
  fingers) or a readout read from a distance (the tuner's note, a clock,
  a tempo, the quiz's score).
- **Plain words.** "Slower", "Key", "Clean", "Just playing". Technical terms
  (dB, semitones, impulse response) only in Advanced places.
- **Many households, one Mac each.** A library and its journal live on
  one Mac, shared by the people practicing there (*People*); only what a
  person sends (a report, a mix) goes to another Mac. A library another
  Mac has touched (a folder synced or moved, Migration Assistant) still
  loses nothing (*Import*). A loss of someone's data is weighed as one
  that would reach many people.
- **Laptops first.** Most people practice on a Retina laptop, some beside
  an external or second display: screens are designed for laptop sizes
  and Larger Text, contrast is checked on Retina, and work done while a
  song plays counts against the battery.
- **You compared with you.** Every number is the user's own. Nothing is
  compared with other players.
- **Blank is not zero.** A day with no practice, or a reading the app could
  not take, is shown empty, never as 0. Any conclusion says how much it is
  built from ("from 9 sessions") and says "not enough yet" below a floor.
- **Color is never the only signal.** Every status has an icon or a word.
  Chart palettes are checked for color-blind readers (see *Colors*).
- **Every control can be pressed by an assistive app.** In a window, choices
  are buttons, segments and radio buttons, not SwiftUI pull-down menus or
  pop-up buttons, which the accessibility audit finds have no press action.
  (The menu bar and context menus are the system's own.)
- **The practice method ships in our own words.** It follows Dr. Molly
  Gebrian's research on practicing (*Learn Faster, Perform Better*, Oxford
  University Press, 2024), credited in the About box. Where the two differ,
  her interview [*Practice Less, Learn Faster: The Science of Better
  Practice*](https://www.youtube.com/watch?v=BegYP8cawQw) (TrueFire) is the
  source of truth: breaks of at least 5 minutes every 25 to 30 minutes, and
  a long break after 60 to 90 minutes. No material from the
  maintainer's private lesson binder or teacher ships in the app: scales,
  chord shapes, cards and lessons are generated from music theory.

## Structure

### Opening the app

1. **Tuner** fills the window: the built-in tuner (note, flat/sharp needle,
   six strings, "I'll use my own tuner"). Buttons: *Skip* and *I'm in tune,
   start playing*. *I'll use my own tuner* stops opening on the tuner, says
   where to turn it back on (*Open on the tuner*, Settings › General),
   naming whose it turned off where someone else practices too
   ("PracticeKit will open on Play for Sam."), and goes on as *Skip* does. While it shows, the sidebar has nothing
   chosen, as the tuner is none of its screens: choosing one there,
   Today's too, *Start a Session…* in the bottom bar, or dropping songs
   on the window leaves the tuner for that screen. Left that way, the
   guitar counts as tuned, as *I'm in tune* does, when the last string the
   tuner heard was in tune, so a plan made then leaves Tune out.
2. **Play** opens with the person's current rig: on after *I'm in tune*,
   off after *Skip* or *I'll use my own tuner*.
3. Today's session, Progress and everything else are one click away in the
   sidebar.

**While the journal isn't open,** every window, Settings and a Review
window show the journal screen instead, and the menu bar has nothing of
it (no File › Who's Practicing): why, in a sentence, with *Try Again*
(Return) and, where there is something to do in Finder, *Show in
Finder*, which shows the journal's folder, what stands in the way of it,
or, for a permission refused, the app's own folder that holds it. It says "practice history", never "journal", the
Journal page's word, as all copy about what the journal keeps does
("Couldn't read today's goals and your week from your practice
history."), and its
symbol isn't the Journal page's. Its titles:
"Can't Open Your Practice History"; "Your Last Change Wasn't Saved", once
a save failed and closed the journal, undoing the change, so a disk that
frees space can't bring it back; and "PracticeKit Is Already Open", while
another copy holds it, with Try Again alone. Why it couldn't open, or the
change be saved, is one of; after a save, the sentence begins
"Everything before it is safe.":

| Why | It says |
| --- | --- |
| A newer PracticeKit used it | "Your practice history was last used by a newer version of PracticeKit, which this one can't read. Click Check for Updates to get it." *Check for Updates…* (Return) alone, as Try Again can't open it; in a build that can't update itself, "… Install the newest PracticeKit to open it." with no button |
| Part of it is missing | "Part of your practice history is missing. If you moved or deleted any of its files, put them back (Show in Finder opens its folder), then click Try Again." |
| The Mac is almost out of space (under 100 MB free) | "Your Mac is almost out of space: free some in System Settings › General › Storage, then click Try Again." Try Again alone: no Show in Finder, whose folder is the one not to empty |
| No permission | "PracticeKit isn't allowed to change the folder your practice history is kept in. Click Show in Finder, choose File › Get Info and turn Locked off. Then click the lock, give yourself Read & Write under Sharing & Permissions, and choose Apply to enclosed items from the menu at the bottom. Then click Try Again." (Finder's own words and steps, as the Mac User Guide gives them, Locked first, as a locked folder can't be changed whatever its permissions: the one recipe every banner and screen gives, `LibraryProblems.readAndWriteSteps`) |
| Something in the way | "Something named “journal.store” is in the way of your practice history. Click Show in Finder, drag it to your Desktop, then click Try Again.", naming it |
| Anything else | "Your practice history is still on this Mac, but PracticeKit couldn't open it. Click Try Again.", or, after a save, "Everything before it is safe. Click Try Again to carry on." Try Again alone: nothing in Finder to do |

Once Try Again has failed, the sentence begins "Trying again didn't
work.", so the screen changes. Then, but on a full disk, which a new
journal needs room on too, the screen also offers *Start Over…*, and the
sentence ends "If it still won't open, click Start Over: your practice
history so far is kept on this Mac."; for a newer journal, only a Debug
build offers it, as a branch build and a `main` build share one journal
(the app's journal host refuses it otherwise, whatever asks). It asks
first: "Start over with a new practice history?" — what it does, then
what it keeps: "Everyone starts again: the people who practice here and
all their practice. Nothing is deleted: your practice history so far is
kept on this Mac, but PracticeKit can't show it again. Your songs stay in
your library." *Start Over* (destructive, the default, as the HIG's
Empty Trash: the person chose Start Over… to get here, and nothing is
deleted) and *Cancel* (Escape). Start Over opens the journal once more and keeps it if it
opens now; else it sets it aside beside the new one (docs/data-model.md,
*Files beside the store*).

With nowhere on the Mac to keep a journal, which only a damaged copy of
the app meets, it says so with no button: "This copy of PracticeKit is
damaged, so it has nowhere to keep your practice history. Download
PracticeKit again and replace this copy." VoiceOver says the title and
the sentence as the screen shows, and again at each Try Again or Start
Over that fails, once for all the windows. Try Again that works opens
every window afresh.

**While the practice history updates,** after a build that sums up
practice another way, each page that reads those sums (Today, so Start
waits, Progress, the Journal page, the Daily Quiz and the Share
Practice Report sheet) shows the update in its place, for the person
practicing, until it ends. Under way: "Updating Your Practice
History…", "This version of PracticeKit sums up your practice a new
way, so it's going over everything you've played. Nothing is lost.",
with a bar for how far it has come. Failed: "Can't Update Your
Practice History", "Nothing you've practiced is lost, and your songs
still play from the sidebar. Click Try Again." with *Try Again*
(Return). Once Try Again has failed, the sentence begins "Trying again
didn't work. A newer PracticeKit may fix it: click Check for Updates."
with *Check for Updates…* (Return) first and *Try Again* beside it; in
a build that can't update itself, "Trying again didn't work.
Installing the newest PracticeKit may fix it." with *Try Again*
(Return) alone. Choosing someone else begins theirs afresh.

**When the journal started afresh,** the main window says so once, as an
alert with *OK* (Return) and *Show in Finder*, by a flag in the app's
settings, in about sixty words, as an alert's message is short (HIG,
*Alerts*): what starts again, where the earlier takes are, what to do,
and where the rest is said. After a change of shape set the earlier
journal aside, once per journal version, it is titled "PracticeKit
started a new practice history." and says "This version keeps practice
in a new way, so streaks, goals, people, setlists, and each song's
details and setup start again, as do each person's settings, including
the guitar input and pedals. Your earlier takes stay in your library:
click Show in Finder to find them. To list your songs, choose File › Add
Songs Again. Help › What Started Again says more." (*Songs*, *Songs
PracticeKit has no details for*), saying what starts again, as an empty
Journal and a streak of none would otherwise read as a fault, and
opening on the change rather than on what can't be read, which read as
a fault too. It names the two settings whose fresh start looks broken
(a tuner deaf on Input 1, a page turner doing nothing), and the File
menu's item, as Help does, which stays where a button at the window's
foot goes. A button is clicked, a menu item chosen, as Apple's style
guide has it. Show in Finder opens the
library's folder, where the earlier takes are to listen to; the history
set aside is for PracticeKit alone to read. For a library that keeps a
journal of its own, as 0.4.0 and the builds before it kept it
(`.practicekit/journal.store`), checked at launch and at each library
opened, once ever, as the library keeps it until the person removes it,
it is titled "This library's practice history is from an earlier
PracticeKit." and says "This version keeps practice in a new way, so
streaks, goals, people, setlists, and each song's details and how it
was set up start again, as do the settings chosen then, including the
guitar input and pedals. Its takes stay in each song's folder: click
Show in Finder to find them. To practice its songs, choose File ›
Import Songs. Help › What Started Again says more." A song
had one setup then, not one a person, and its folder is named by its
title, so its takes are found by the song's name. It claims no new
start, and no one gone, as it may show long after this version's
history began and everyone was added to it: for a library chosen in
Settings, or at the launch after a change of shape's notice. That
library's songs sit in folders named as songs were then, which the scan
for songs without details doesn't read, so this never shows beside Add
Again's notice. Show in Finder opens the library's folder. With both
due, the change of shape is said first, and the other at the next
launch.

**Help › What Started Again** says it all again, in a window of its
own with *Show in Finder*, once either notice was shown on this Mac
(the change of shape's while the journal is at that version), and is
not in the menu where nothing started again. The notice is said once,
to whoever opens the app first, so the menu is where anyone else who
practices here, or the same person later, finds the full list: the Help
menu is where a Mac app says what changed in a version. It says it in
short paragraphs, and the way to a take as numbered steps, each folder
between the library's and a take named, as a person follows them in
Finder with the window beside it; Show in Finder opens the library's
folder itself, where the first step begins, not its parent with it
selected. The ways to list songs again and to import them are the File
menu's, as the page is read later, once the main window's notice may
be gone. For a change of shape:

> This version keeps practice in a new way, so PracticeKit started a
> new practice history. Everything starts again: the people who
> practice here, with their streaks, goals, progress and takes; your
> setlists; each song's sections, chords, lyrics, key, tempo, tuning
> and capo; and each person's setup of it: mix, speed, the Key you set,
> the click, Match Your Tuner, chord shapes, rigs and tab part.
>
> Each person's settings are their own now, and start at their
> defaults. Choose the guitar input and the appearance in Settings ›
> General, the pitch of A in Settings › Advanced and what each pedal
> does in Settings › Pedals, and set up rigs A to D on Play.
>
> Your earlier history is kept, set aside on this Mac. Your earlier
> takes stay in your library's folder. To listen to one:
>
> 1. Click Show in Finder below.
> 2. Open Songs, then a song's folder, named by a long code rather than
>    its title.
> 3. Open takes, then a folder in it: there's one for each person who
>    recorded.
> 4. Select a take and press Space.
>
> To list your songs, choose File › Add Songs Again in the main window.
>
> Anyone else who practices here can be added again: click the name at
> the top of the sidebar, then Add a Person.

For a library's own journal, whose song folders sit in the library's
folder itself, each named by its song's title:

> This library holds a practice history from an earlier PracticeKit,
> which this version can't read: the people who practiced with it,
> their streaks, goals, progress and recorded takes, its setlists, its
> songs' sections, chords, lyrics, key, tempo, tuning and capo, and how
> each song was set up: mix, speed, the Key you set, the click, Match
> Your Tuner, chord shapes, rigs and tab part. The settings chosen in
> that PracticeKit aren't read either.
>
> Each person's settings are their own now. Choose the guitar input and
> the appearance in Settings › General, the pitch of A in Settings ›
> Advanced and what each pedal does in Settings › Pedals, and set up
> rigs A to D on Play.
>
> That history and its takes stay in this library's folder. To listen
> to a take:
>
> 1. Click Show in Finder below.
> 2. Open a song's folder, named by its title.
> 3. Open takes, then a folder in it: there's one for each person who
>    recorded.
> 4. Select a take and press Space.
>
> To practice its songs, import their original song files: choose
> File › Import Songs in the main window.
>
> Anyone who practiced with it can be added, if they aren't already:
> click the name at the top of the sidebar, then Add a Person.

Both, when both were shown, the change of shape first.

### Sidebar

| Group | Item | Purpose |
| --- | --- | --- |
| (top) | Person | "Who's practicing?" menu: each profile, and *Add a person…* |
| Practice | Play | Free play through the rig, with a metronome, drone, groove, song or looper |
| Practice | Today | Plan and run today's guided session |
| Practice | Progress | Are you getting better? Charts and findings |
| Practice | Journal | Calendar, lesson days, 12-week block, collapsible days |
| Library | Songs | Songs by group, song player |
| Library | Import | Add songs; queue and progress |
| Library | Setlists | A person's lists of songs to play one after another |
| Learn | Theory and cards | Circle of fifths, fretboard, lessons, flash cards |
| Learn | Daily Quiz | Ten questions once a day that adapt to the student; streaks and ratings |
| (bottom) | Settings… | Opens the Settings window (⌘,) |

Icons follow the Listening Room style (SF Symbols in the app).

A page draws its own title, so its window hides the toolbar's (the
window keeps its title, which the Window menu, Mission Control and
VoiceOver name it by); the Metronome, the Tuner and Settings, which draw
none, show theirs. The Play page titles its window "Play", as every page
names its window.

A song's row shows its cover art, decoded no larger than it is drawn; a
song with none shows its symbol on a gray rounded square the size of a
cover. A song that can't play, its separated tracks missing, shows a
crossed-out note at the sidebar's symbol size, says so to VoiceOver, says
why and what to do in its help, which starts with its full name, as the
row may cut it short ("Harbor Road can't play: its separated tracks are
missing. Choose Import Again… in its menu to play it."), and offers
*Import Again…* in its menu.
Chosen, it says *Can't Play “Harbor Road”*, naming the song, as the
toolbar's title is hidden: "This song's separated tracks
are missing. Importing the file it came from again makes them anew and
keeps its sections, chords, takes and practice." That's so: an import
of the same recording, known by its length, goes into the song's own
folder, replacing only the tracks (and the cover, if the file has one),
and a tempo the person confirmed stays. Every *Import Again…* opens the
file panel saying "Choose the file “Old Demo” came from." Every row's menu offers
*Rename…*, as *Song › Rename…* does for the song the window shows
(the HIG asks a context menu's commands to be in the menu bar too), which
asks for the song's title in a sheet titled "Rename
Song", its title filled in; a title the journal couldn't save is said in
an alert, "PracticeKit couldn't save the new title for “Old Demo”. Click
Try Again to save it once more.", with *Try Again* (Return) and
*Cancel*; one the journal refused as invalid, which it would refuse
again, "PracticeKit couldn't save the new title for “Old Demo”, and
trying again won't help.", with *OK* alone. And *Move to Trash…*
(*Moving a song to the Trash*, under Settings). The row's menu, in
order: *Import Again…* (only for a song that can't play) | *Add to
Setlist* ▸ | the statuses | *Rename…*, *Choose Artwork…* | *Move to
Trash…*. After the songs, a *Trash* section lists the songs in the
Trash by title alone, only while there is one, and folds, as Finder's
sections do, kept folded or not between launches; folded, its header
counts the songs in it, as Notes counts the notes in a folder, so a
song moved there is seen to go somewhere. *Put Back* is in each
row's menu (*Putting a song back*, under Settings). Every
row's help gives the song's whole name, which a narrow sidebar cuts
short.

### The Song menu

What acts on the song the window shows, the one chosen in the sidebar
or the one a session plays, every item alike, has a menu of its own,
**Song**, after Go and before Playback (File · Edit · View · Go · Song
· Playback · …), as Mail's Mailbox comes before Message; SwiftUI can't
put a menu before View, where Music has its Song menu. In its groups:

1. *Rename…*, *Choose Artwork…*, *Song Tempo…* (⌥⌘B) and *Tuning and
   Capo…* (⌥⌘U, as ⌥⌘T is the Mac's Show Toolbar): the recording's
   own facts, set once per song;
2. *Song Status* ▸ and *Add to Setlist* ▸: where the person stands with
   it;
3. *Import Tab…*, *Remove Tab*, *Import Lyrics File…*, *Remove Lyrics*:
   each file's import beside its removal;
4. *Import Again…* (for a song that can't play) and *Move to Trash…*
   (⌘⌫; *Put Back* for a song chosen in the Trash).

"Rename…", as the menu's name says Song. Every item is always there,
dimmed where it can't act: no song shown, the journal not open, or a
sheet in front, so the menu keeps its shape (HIG, *The menu bar*). File
keeps *New* ▸, *New Setlist…*, *Open Report or Reply…* (⌘O) | *Close*,
*Close All* | *Import Songs…* (⇧⌘O), *Add Songs Again* | *Export
Practice Mixes…* (⌘E), *Share Practice Report…*, *Send Reply…* (⌘↩) |
*Who's Practicing* ▸.

**Choose Artwork…** asks in a panel over the window: "Choose a picture,
or a song file that has artwork, for “Harbor Road”.", its button
*Choose*. It offers every picture ImageIO reads, so one it can't is
never offered to be refused (pictures only: a kind ImageIO reads that
isn't one, such as PDF where a Mac reads it, would be), and song files, as *Import Songs…* takes
them, whose artwork is used; a file of any other kind is read as a
picture, as ImageIO reads more kinds than are known as pictures. The
picture's middle square is kept, upright and no larger than 1400
pixels a side, as JPEG, or PNG where it's partly clear: a cover is
drawn filling its square, centered, as Music draws one, and a player
that fits rather than fills would otherwise letterbox it in every mix.
It is always made anew, never kept as the file has it: a file can
carry what no tag shows (a place, a comment, bytes after the picture,
text in its color profile, so it is drawn again in sRGB), which every
mix would carry to whoever it is shared with. A picture of
more than 120 million pixels is refused unread (`CoverArt.cover`), as
every cover read for a mix or the sidebar is (`CoverArt.mostPixels`). It
is written in the song's turn, as an import writes a cover, after any
cover asked before it, and every window reads the library again, so
the sidebar, the player and the pickers show it; VoiceOver hears
"Artwork changed". A second *Choose Artwork…* waits, dimmed, until the
first is saved or said.

*Edit › Undo Artwork Change* puts the old cover back, or none, and Redo
the new; each shows the song, and quick steps land in the order taken.
Undo is held while the window is open, and ends once the song's cover
changes another way (*Save Artwork Again*, *Separate Again*), so it
never puts an older cover over a newer one. A choice whose cover is
written as Undo or Redo steps, its step's cover written after it,
offers no Undo of its own, which would put a cover back over the wrong
one. There is no confirmation
and no copy in the Trash: Undo is enough, and choosing the song's own
file brings its artwork back.

What can't be used is said in an alert titled for the case, each with
what to do: "“Harbor Road.m4a” Has No Artwork" ("Choose a picture, or a
song file that has artwork."); "Couldn't Use “Poster.png”" (a damaged
one: "It isn't a picture PracticeKit can read. Choose another picture,
or a song file that has artwork."; a song file's artwork that isn't
one: "Its artwork isn't a picture PracticeKit can read. Choose a
picture, or another song file that has artwork."), each with *Choose
Another File…* (Return) and *Cancel*; a file that couldn't be read
("PracticeKit couldn't read it. Choose it again, or another picture or
song file.") with *Choose a File…* and *Cancel*; and "Couldn't Save
the Artwork", why in Choose Artwork's own words (the library out of
reach, the song gone, the disk full, a folder that can't be written),
with *Try Again* where trying again can work, else *OK*. A song in the
Trash is said as in the sidebar's Trash ("“Harbor Road” is in the
sidebar's Trash. Put Back takes it out and saves its artwork."), with
*Put Back* and *Cancel*: the Song menu and the sidebar wait behind
the alert, so a step there couldn't be taken. The words say "artwork"
wherever a person reads them, as Music does: Settings' *Look up missing
artwork*, the export's notes, an import's rows.

### Navigation

- **Back and Forward** in the toolbar (⌘[ and ⌘]) remember every screen
  visited in the window, including jumps between sections (a song's "learn"
  links, a journal day opened from Progress).

### Bottom of every screen

Two strips stay visible on every screen, and the bar holds the click:

1. **Rig strip:** the current rig with ‹ and › to switch, a hint of what is
   next ("Chorus coming: B, Crunch"), **Guitar** volume with a live input
   meter (green, yellow when too hot), **Song** volume (a quiet and a loud
   speaker at the slider's ends, as the system's volume has), *Tuner*,
   *Rig on/off*; where the bar has no room for them with the rig's name
   whole, and in a session always, a guitars button that opens them (2,
   below). When the amp stops by itself (the sound devices changed, the
   guitar's sound stopped), its controls go and *Amp Stopped* stays in
   their place, behind a yellow warning sign with a black mark, its help
   tag saying why: it opens Play, whose note says why and turns it on
   again, and on Play scrolls back to that note, VoiceOver's focus on
   it. Where its name doesn't fit, and in a session always, the sign
   alone stays, as the guitars button does: a session's forms keep the
   guitars button's width at the bar's end, and at 922 points, the window
   a 1024-point screen opens, that leaves about 3 points spare, too few
   for the words.
2. **Player and session bar** (iTunes-style): back to loop start, play/pause,
   stop; a display with the song or current step ("Step 2 of 7: Cold run",
   just "Cold run" where that doesn't fit, and the session's time and the
   step's, or the step's alone, in the order below; with a song open, its
   position and length, "0:00 of 3:24", or the position alone where both
   don't fit, never a length cut mid-number, VoiceOver hearing both either
   way, in digits that don't shift as they tick), a progress strip (the
   steps done filled, the one on in the accent color and those to come
   outlined, or a song's played part filled in its outline, each part
   3:1 or more against the display, as a graphic that carries meaning
   is: what is behind in the label color, what is to come outlined in
   it, and the accent only on what is current, as on a selection), BPM
   (the song's tempo as it plays, but in a step with a tempo of its own
   the step's click's until the song plays on its beats, as that tempo
   is the step's exercise and a narrow bar leaves the click only its
   button; with no song in the window, the click's, the tempo a person
   plays to, as the click beside it holds it, another window's song's
   own click or the metronome; the click's said to VoiceOver as the
   click's, "Click at 80 BPM", apart from a song's "92 BPM", and shown
   only while it clicks or the step has a tempo of its own, so Tune or
   Rest shows "–", no tempo left over from the step before; a song's
   estimated tempo said "about 92 BPM", its help tag saying it is
   estimated, to check with Song Tempo (⌥⌘B), as the figure has no room
   for the word; "–" said "No tempo"), key
   and the step's count of clean in a row, "0 of 5" over "in a row" (not
   "0 clean", which read just after a clean cold run as the Clean not
   taken), which VoiceOver hears as the dots say it; on a step that asks
   for the day's cold run (a song step or a Cold run step), until that run
   is marked, "Cold" over "run" in its place, as wide, as the cold run is
   none of the count. Where a run marked goes toward no count (a Cold run
   step once its run is marked, a scale's run from memory and its free
   play after it, a review's run through, its run once more, and a review
   that takes no more), the
   count's place shows nothing and VoiceOver hears none, as the coach
   shows no dots there. While the step's song can't play, Return takes
   no runs, so neither the bar nor the coach asks for one: the count's
   place shows nothing, not "Cold run" either, as the coach shows no
   dots, no prompt to play and no loop to play, until the song can play
   or plays with the click. Paused, the count stays, as the runs go on
   from it. The place keeps its width, so the bar holds still as the
   step's stage changes. The key reads as the Key control says it:
   the key heard, or with the recording's key unknown "Original", "Up 2"
   or "Down 1", never a bare "+2", and with no song "–", said "No
   key"; without a session it takes the room
   of the widest it says anywhere the song moves, "Down 12" or the
   widest key, so moving the key never moves the bar's other parts as
   the song plays. With no song open it says "Choose a
   song in the sidebar to play it here.", or where that doesn't fit
   "Choose a song in the sidebar." or "Choose a song.", never cut
   mid-sentence. A song open with nothing to play yet says so in that
   place, as its page does: "Loading the song…" or "Loading…" while it
   loads, and where it can't play, "Can't play:" and what its page
   offers ("try again, or import it again", "try again", or "check
   Sound settings"), or "Can't play." where that doesn't fit; VoiceOver
   hears the whole sentence at any width. The bar says a song's state
   only while its page is open: outside a session the bar's song is the
   page's, and in a session the line is the step's clock.
   During a session it adds *Pause/Resume* for the session timer,
   *Stop*, *‹ Previous*, *Next ›* and *Focus*.
   Where the bar is narrow, its parts give way in turn. The click goes
   first, down to its button, or in a step with a tempo of its own to
   that tempo between − and + (3, below). Then, in a session, each of the
   display's two lines takes its longest form that fits, on its own: the
   title whole ("Step 2 of 7: Cold run") or the step's name alone ("Cold
   run"), the clock whole or the step's time alone ("Step 4:00"). The
   step's time is laid out as wide as when it runs past ("−0:12"), so a
   step running over widens nothing. The display is as wide as the wider
   of its lines, and the room it doesn't need goes back to the click. In
   a session the bar's forms are decided by the window's width and the
   session's fixed facts (a song beside it, the rig on or off), never by
   the step: stepping never moves a control under the pointer or turns
   one from one form to another, though the steps' displays differ in
   width (a longer name, a step's own tempo). *Next Step*, and on the
   last step *Finish and Save* in its place, are one width in each form,
   the wider of the two, so *Stop*, *‹ Previous*, *Pause* and *Focus*
   keep their places on the last step too. As *Finish* comes under the
   pointer where *Next Step* was, and the page's *Finish and Save* where
   *Skip This Step* was on a step whose song can't play, the second
   click of a double-click, as the Mac counts them, doesn't finish the
   session, so a double-click on either on the step before the last
   never does. Session › *Finish and Save* isn't a click, and neither is
   VoiceOver's or Voice Control's press, which finishes.
   Each form shows from the narrowest window where every kind of step
   fits it, and in a narrower one gives way on every step at once, in
   this order. First the song's volume gives way to a speaker button, as
   a narrow Mac window collapses a slider: one click away, not hidden,
   and set once, where the session's buttons are read on every step.
   It's a slider from 1051 points, or 1157 with the rig on, where every
   step fits it beside the buttons' words (a scale step's own tempo is
   the widest). Then the buttons give up their words: *Stop*'s below 950
   points (1056 with the rig on), its icon understood everywhere; then
   *Next Step*'s, as it is the step's main action, below 913 points
   (1019), where on the last step *Finish and Save* is *Finish*.
   *Finish* keeps its word at every width, never a lone checkmark, which
   is too unclear for a novice's way out of a session. Then, with the
   rig on, the guitar's level beside the rig's button, below 960 points:
   a glance that the guitar is coming in, still a click away under the
   rig's button. Then the title is cut at its tail, as the page above
   shows it whole; the clock never is. Until then the display is read
   whole: each line on one line, and each figure on its two lines, never
   wrapped further or hyphenated, as the step's name and clock are what
   a person in a session reads most. Last, a step's own tempo gives way
   to the click's button, below 854 points (912 with the rig on): it
   outlasts the level and the title, as it is the step's exercise,
   raised after clean runs. A step with a tempo has a short title,
   narrower than its clock, so cutting it frees no room, and the tempo
   goes where it would with the title whole. Below it, the button says
   the step's tempo ("Click off: this step plays at 80 BPM"), as does
   the display's "Click at 80 BPM", and Playback's ⌃⌘↓ and ⌃⌘↑ change
   it. This supersedes "− 80 +" in the smallest window (760 points):
   *Next Step* as wide as *Finish* on every step, and the clock laid out
   as past its time, take some 55 points of every step's room, and
   controls that never move under the pointer outrank the tempo's − and
   its + there. Each button keeps its name for VoiceOver and its help
   tag.
   In a session with a song, a step that doesn't open it (*Tune*, a
   scale) keeps the song's volume too, dimmed at the level the song
   plays at, its track drawn, so nothing beside it moves; a popover it
   had open closes as the step changes, which can close the song under
   it. Room left over sits between the click and the display, so the
   session's controls keep to the bar's end, or with the rig on to the
   rig's button there. The rest of the transport never gives way.
   Without a session the song's volume gives way where the display
   doesn't fit beside it. Its waves say how loud the song is (none, with
   a slash, wherever it reads 0%), the speaker as wide whatever its
   waves; VoiceOver hears "Song Volume" and the level; and it opens the
   slider in a popover, which takes the arrow keys as it opens (a Mac's
   slider takes keys only with Keyboard navigation on), and Escape
   closes. Playback › *Song Quieter* and *Song Louder* (⌘↓, ⌘↑, as the
   Mac's music players turn theirs) do what the arrows do, from any
   screen, as Space and Return, which play and mark runs, never reach
   the button. Each press is 5%, onto whole 5%s: from 82%, 80% or 85%.
   Without a session, the click gives way before a song's name, down to
   its button, for up to 120 points of it, about 20 characters ("Rain
   on the Tin Roof"); the song's volume and then, last, the rig's
   controls give way only before its first 80 points, as the rig on
   with no session is a person playing along, its level and Stop at
   hand. Past those, the name is cut short before them, showing as much
   as the room they leave. So a short name ("Harbor Road") shows whole
   at every width, one of 20 characters wherever the click's button
   leaves it the room, as at 1200 points with the rig on, and a long
   one leaves the rig's controls whole at 922 points and the song's
   volume at 1024 with a starting rig's name ("Clean", "Crunch"); a rig
   renamed longer costs its controls at 922 whatever the song's name
   (#568). Only the name counts: the line under it, the position or a
   song still loading, never moves the bar's other parts, so they keep
   their forms as a song loads. But the lines are never narrower than
   that line's shortest forms ("Can't play.", "Loading…", "0:00"),
   whatever the song is doing, so a short name ("Tide") never cuts them
   to "Can't…"; at 960 points the song's volume gives way to its button
   before they do. With
   nothing playing, the display keeps to 160 points in all, its title
   and sentence in shorter whole forms ("No song", "Choose a song."),
   never "Nothing pl…", so nothing gives way for it. The rig, while it
   is on, sits
   between the display and *Start a Session…*, its controls whole, never
   its name cut ("Ri…"), or where they don't fit a guitars button, named
   for the rig, which opens them in a popover, *Rig*, which Escape
   closes, its first control focused as it opens where Keyboard
   navigation is on. In a session it sits at the bar's end, after the
   session's controls, always that button, with the guitar's level
   beside it from 960 points (above). In a fixed place on every step, it
   never moves, and nor does *Next Step*'s edge beside it, which the hand
   reaches for most; the session is driven by ⌘→, Return and Delete, so
   *Next Step* not being the bar's last costs little. The next section's
   rig ("Chorus coming: B, Crunch") shows over the bar's end: out of a
   session cut short rather than over the display, and in one whole,
   from the rig's button over the session's buttons beside it, as the
   button alone has no room for it.
3. **The click**, in the same bar: *Start the Click* (⌘K, also in the
   Playback menu, with *Click Slower* (⌃⌘↓), *Click Faster* (⌃⌘↑) and
   *Tap Tempo*, so a step's tempo changes from the keyboard or a pedal
   whatever room the bar leaves the click; in a text field the keys are
   the field's),
   *Click Slower* and *Click Faster* by 5 BPM ("Click 5 BPM slower", or
   where they go when that isn't 5 away: "Click faster, to 30 BPM" from a
   song's 23), disabled in the bar and the menu at the slowest and fastest tempo a
   person sets (30 and 240 BPM), *Tap* (tap in time, a few taps or
   more), and a light for each beat of the bar, the Metronome window's
   lights drawn small, a gap between
   groups; with a song's own click, a light a click of its bar, the
   first accented, ticking with it in the bar and the Metronome window,
   as the song plays or its click plays on while paused, and through a
   run's or Record's count-in, its click on or off, a light a count-in
   beat of its bar, as the Metronome window lights its own. While the
   click is a song's own, the song's speed sets it:
   the bar's − and + are then *Song Slower* and *Song Faster*, the
   Playback menu's *Slower* and *Faster* (− and =), step the song's
   speed as they do, and are disabled, as they are, at its slowest and
   fastest; *Tap* is disabled, and in the menu so are *Click Slower*,
   *Click Faster* and *Tap Tempo*. VoiceOver hears the bar's click
   controls as the *Click*, whichever click they hold.
   The tempo opens the Metronome window for the meter,
   accents and spoken count; it keeps its width as the click starts and
   stops and as its tempo changes, as wide as three digits, so nothing
   beside it shifts from 99 BPM to 100. Where the bar has no room for
   all of it, the click gives way a piece at a time: *Tap* (and a song's
   own click's − and +, the Playback menu's *Slower* and *Faster* doing
   the same); the tempo's steady wording, for the tempo alone ("80
   BPM", "about 92 BPM"), the button's metronome, filled or outlined,
   saying whether it clicks; the lights; the tempo's words, leaving the
   number alone between the metronome's − and +, "− 80 +", as a step's
   tempo is its exercise; and those, leaving the button. Beside a song
   whose own tempo the display shows, another number, the metronome's
   shorter forms keep the click's name, "Click 100 BPM" and "− Click 100
   +", so a novice never reads the two as one song's two tempos; a song's
   own click, "about 92 BPM", and a step's, which the display shows, need
   none. Each form is
   as wide as three digits, so a tempo from 95 to 100 never takes the
   room that keeps the click in its form, and ⌘K never moves + under
   the pointer. In a step with a tempo of its own, "− 80 +" stays until
   the display's longer lines, the song's volume, the session's buttons'
   words and the rig's level have given way and the title is cut, and
   goes last, by the window's width, on every step at once (2, above).
   − and + say the tempo they leave to VoiceOver ("85 BPM"), so a press
   is heard. VoiceOver hears the tempo's
   whole wording however short it shows; where it doesn't show, the
   button says it, to VoiceOver and in its help tag, with what to know
   of it ("Step's click at pause: 80 BPM"), which nothing else in the
   bar would say. ⌘K starts and stops the click in any of them.
   Practicing to a click is how slow and right
   becomes fast and right, and beginners skip it because it's harder, so it
   is never more than a key away:
   - A step with a tempo of its own starts the click at it: the warm-up
     at 60, the scale at the tempo of the gate part being played (80,
     then 60). The click is the step's while it lasts, but while a song
     with found beats plays, the song's own click is heard, as it is set,
     and the step's is held silent, to come back at the step's tempo as
     the song pauses: two tempos at once would fight, and the song sets
     the one played to. The bar says both, "Click: about 92 BPM" and,
     where there's room, "Step's click at pause: 80 BPM", as the
     Metronome window always does; one press stops
     or starts both. A rep away from the song keeps the tempo heard, the
     song's as it played, even marked once it pauses and the step's
     click is back, until a rep is marked or the step changes. Paused, a song's own click stays as it was
     set, silent, and nothing about it is saved. The next step, or the session's end,
     stops a click the step started, never one the person started.
     Turned off, the tempo reads "Click off: 80 BPM", and the bar adds
     "This step plays at 80 BPM". A sound that borrowed the click, as a
     scale heard to its own beat does, gives it back: the song's own
     click beside a song with found beats, otherwise the metronome.
   - Two clicks never play at once: while the metronome clicks, for the
     person, a step or a count-in, a song's own click is held silent.
   - On a song with found beats, the click is the song's own, following
     the band where it speeds up or slows down, and the bar shows the
     tempo it clicks at alone, paused or playing, as about that, short:
     "Click: about 92 BPM", or "Click off: about 92 BPM". Where there's
     room a line beside it says the rest, as its help and VoiceOver always
     do: "Following the band", with "; tempo estimated", the Tempo row's
     word, until the song's tempo is confirmed (Song Tempo), and "; the
     song's tempo is 104" when the click can't play the tempo confirmed.
     A narrow bar lets its − and + go before the tempo. Paused with its
     click on, the button says *Start the Click*, as nothing is heard,
     and to VoiceOver "Off until Play", or where the button stands alone
     the tempo's own words, which say as much, and the bar says the
     click comes in as it plays: "Click at Play: about 92 BPM". *Start the Click* on a paused
     song plays the song's own click on from where it stands, heard at
     once, in the song's own sound. Play comes in on the click's bar, as
     after a count-in: the song waits less than a bar, so its own click's
     first lands on the next one heard in the same place in the bar, and
     the click carries on with no gap, none twice, and every bar whole,
     wherever Play starts the song (a bar before the loop with the
     lead-in on, the loop's start after its times, a setlist's song from
     the top). In a bar longer than about 4 seconds as heard (a slow song slowed
     down), it comes in on the next beat instead, a bar's wait being too
     long; Space in the wait pauses, the song where it was.
     Past the last beat found, as the song's last notes ring out, the
     click keeps the tempo of the last few beats to the song's end, and
     on past it played on while paused there, so a click that's on is
     heard there too, and the button never says *Stop the Click* over
     silence. A metronome the person
     started before the song opened, or before its beats were found,
     hands over to the song's click when it plays. ⌘K and the Metronome
     window answer for the song in the window last in front, and once it
     closes the one opened before; the bar answers for its own window's
     song. With two songs open, a metronome started beside one keeps on
     as the other plays, its own click held silent, so one click is
     heard; and of two songs' own clicks on at once, one playing and one
     played on while paused, say, the one that came on last is heard, the
     other held silent until it goes, and its window's bar shows and
     stops the one heard. Play hears the song that plays: another's
     click played on while paused stops, on for its own Play. ⌘K with the
     Metronome window in front does what the bar's button does: the window
     shows the song's click and the tempo it clicks at in place of its
     own, in the bar's words, between − and + that step the song's
     speed as the bar's do, *Song Slower* and *Song Faster* (disabled
     while Song Tempo is open over the
     song; the Playback menu's - and = keys act on the window in front,
     so neither names them here), with "− and + change the song's
     speed.", and
     its *Start the Click* and *Stop the Click* are the bar's; the
     metronome's settings, which the song's click doesn't play (the
     rhythm, the sound and count-in, the gap click and the speed
     trainer), are dimmed, under a line saying the song's click is set in
     the player, in its *Click* row. On a
     song whose beats weren't found, or are still being sought, the
     metronome starts at the song's tempo at its speed, not the last one
     set, and follows that song's speed as it changes, and its tempo
     corrected in Song Tempo or that undone, while it keeps that tempo
     (not a session step's own, nor another window's song's speed, though
     it plays at the same tempo), the bar saying
     "Following the song's speed" beside it where there's room, and in
     the tempo's help and to VoiceOver, until it no longer does; once the
     search ends without beats, the *Click* row says so: "The drums have
     no steady beat to click on. ⌘K starts the metronome at the tempo you
     hear, and it follows Speed until you change the click's tempo." (not
     "the song's tempo", which the app means at full speed); a tempo
     the speed trainer or the person sets after that stays when the click
     stops and starts again, and when the song's speed changes.
   - The song's click is turned on in the player's controls, its *Click*
     row's box reading *Click along with the band*, which says what it
     does alone, followed by words of its own, in the text's color:
     "Tempo estimated" until the tempo is confirmed, and "The song's
     tempo is 104" when the click can't play it;
     turned on, its volume appears beside it (between two speakers), as
     the person left it when it was last on (kept with the song), and
     *Beats in a bar* (2, 3, 4 or 6) below, with "Same for everyone who
     plays this song" under it (and as the picker's help), as the bar is
     the song's while the click beside it is the person's. The row's
     labels keep the
     widest one's width, so nothing jumps as these rows come and go. When it plays every second or third beat
     found (Song Tempo, below), it starts from whichever of the first two
     or three begins the run struck hardest on average: the first beat
     found is often a pickup or a fill, and counting from it would click
     every "and". The accent counts clicks from the first played, which
     is often not a bar's first beat, and telling beat 1 from beat 3 by
     how hard each is struck isn't reliable, so *Move Accent* (beside
     it, and in the Playback menu) moves the accent on one click, around
     the bar; it is saved with the song, and beside the button the row
     says where the accent is ("Accent on click 2 of 4"), as a move
     can't be heard while paused; a shorter bar keeps it within the bar,
     as the click plays it. A click on every third beat found
     plays dotted beats, and a player who reads 6/8 and picks 6 would
     hear an accent every third bar, so the row says "Count the clicks,
     not the quick notes between them: usually 4 a bar, or 2 in a song
     in 6/8." A click splitting each beat found in three is a waltz heard
     once a bar, 3 clicks to it (or 6), never 2 or 4: when a change of
     the song's tempo makes it so (one made before the beats are found,
     once they are), *Beats in a bar* goes to 3, the accent back on the
     first click, and a change that takes the click off the waltz again
     (Undo) puts back the bar there was while the song stays open; once
     it is reopened, the bar of 3 stays until chosen again. Redo fits it
     again. The row says "Count the clicks: a waltz has 3 a bar." (", so
     choose 3." if 2 or 4 is chosen after, which stays chosen until a
     change of tempo puts the click on a waltz again).
   - The session's buttons never shrink for it: the click shows as much as
     fits, from everything (with the step's tempo in words) down to the
     tempo alone and then the start button alone, an icon filled while it
     clicks and outlined while it doesn't, never colored: an orange off
     read as on. ⌘K works in every form.
   - A metronome that couldn't reach the speakers (no sound output as the
     app opened) shows, in the start button's place, *No Click Sound* (a
     name where "Click" can't be read as a verb), in words beside the
     metronome with a yellow warning badge where there's room, the badged
     metronome alone where only an icon fits; its help tag says the click
     can't reach the speakers or headphones. Its tempo says so to
     VoiceOver ("No click sound: 80 BPM"), and in words where the sign is
     only its icon and the tempo has room; beside the sign's words, the
     widest form shows the tempo alone ("80 BPM"); never "Click off".
     Pressed, as ⌘K (*Start the
     Click…* while it can't play), it tries the click again, which plays
     if it can; if it still can't, the Metronome window opens on why:
     the sentence at its top, VoiceOver's focus on it, in Start's place,
     with *Open Sound Settings* and *Try Again* (Return, and Space,
     *Try the Click Again* in the Playback menu), Start hidden until
     the click can play. Its Try Again does as ⌘K does: one that works
     starts the click, the click being the answer, VoiceOver's focus
     moving from the sentence to *Stop the Click*; one that fails
     changes the sentence, which then begins "Trying again didn't work.",
     as the practice history's does, and is heard every time, VoiceOver's
     focus brought back to the sentence, or the sentence said again
     where the focus is on it already.

### People

- Profiles on one Mac with a shared song library. Each person has their own
  journal, rigs, cards, goals and progress.
- A **Teacher** profile sees every student's journal and can comment.
  Students see only their own.
- **One person practices at a time, in the whole app** (decided
  2026-12-11): choosing someone in any window's person menu, or in File ›
  Who's Practicing (the people, the one practicing checked), switches
  every window and Settings at once. While a session is on in any window,
  switching waits until it is over, its summary closed, since the summary
  marks the song for the session's person. The person menu still opens in
  every window, its people dimmed under what's left to do ("Sam's session
  is on. Stop it and close its summary, then choose someone else.", and
  "Click Done on its summary" once it has stopped) and Show Session, which
  brings the session's window forward. Someone added meanwhile is added
  without being chosen, which the Add sheet says; nothing waits to
  switch once it's over. Choosing someone else is one step in every
  window, as logging out and in would be: the amp, what plays along with
  it, a setlist, the click, the looper, Learn's and the quiz's sounds, a
  take playing for review and a song playing all stop (the tuner's
  four-second reference note rings out); what was played so far, a take
  being recorded and a quiz left part-way are saved for the person who
  played them; their report being made and a pedal being learned close,
  as does any sheet of theirs; then every screen opens afresh for the
  new person, on their own rigs, pedals and time, and VoiceOver says
  "Alex is practicing now." A song open in a window opens again for them
  from its start. A Review window stays open, its reply signed by
  whoever practices. Removing the person practicing ends their session,
  if one is open, then switches to the first left the same way before
  they go. They're gone from the people at once; what is theirs in the
  journal is deleted in the background, a little at a time, and a
  removal the app quit before finishing goes on as it next opens. Something that couldn't be saved for the person before, and
  wasn't tried again, stays theirs: the window says it with their name
  ("Couldn't save whether Alex finished the lesson."), Try Again saves
  it for them, and nobody else's save of the same lesson or day
  replaces it. A read that failed for them goes with the switch, and
  all that failed for someone goes when they're removed, with their
  rigs, pedals and preferences and a second sitting waiting for them.
- **Takes are each person's own** (#406, decided 2026-12-15): a take
  recorded along with a song is kept for the person practicing, beside
  the song in a folder of their own (`takes/<their ID>/`). A take is in
  real time, so it plays along only with the song as it was recorded:
  at its speed and Key, and with Match Your Tuner as it was, within the
  3 cents a tuner calls in tune (#363). Its
  line says the speed and Key ("Take 2, from 0:12 at 75%, Key up 2
  frets (B minor)"), the key heard named as the Key control names it,
  and a take the player holds out says under its line that it is
  silent, then what the song must play at for it, from the one rule
  the player plays takes by: "Silent now: it plays along only at full
  speed and the original Key, as it was recorded.", "Silent now: it
  plays along only with Match Your Tuner off.", "Silent now: it plays
  along only with Match Your Tuner on, as it was recorded." or "Silent
  now: it plays along only with your tuner at A = 442 Hz (Settings ›
  Advanced), as it was recorded.", the tuner's A worked out from the
  take's pull and the recording's measure. The state comes first, as
  the take's box stays checked: a line that began "Plays along" read
  as the take playing. Only they see
  it in the song's list, play it along, turn it off or delete it, and
  only their report offers to send it; a song others recorded takes of
  says "Takes others recorded show when they're practicing, or in a
  report they share with their recordings.", which is how a teacher
  hears a student's. Above it, while anyone else practices here, the
  player says whose setup it plays, by name, as a parent chosen as
  themselves may set a song up for a child: "This is Sam's own setup of
  the song: mix, speed, the Key you set, the click, Match Your Tuner,
  chord shapes, rigs and tab part. Everyone else who practices here
  keeps their own." It goes, and so does the click's "Same for everyone
  who plays this song" under its bar, as the only other person is
  removed, and comes as someone is added, the song left open. The
  People pane's footer says "Everyone here keeps their own practice
  history and takes on this Mac, their own settings, rigs A to D and
  pedals, and their own setup of each song: mix,
  speed, the Key you set, the click, Match Your Tuner, chord shapes,
  rigs and tab part. A person's history
  starts when they're added, so it may begin after PracticeKit started a
  new one.", as a person added after an update's fresh start finds a
  history shorter than the update. With nobody practicing, as when the
  people can't be read, the takes area says any takes of the song are
  kept and show again once PracticeKit knows who's practicing, and
  Record, left enabled so R answers, says why ("Can't record until
  PracticeKit knows who's practicing: each take is kept for the person
  who played it. The notice at the bottom of the window says how to fix
  that. Your takes are safe, and show here again then.", in place of the
  takes area's line) and announces it; its tooltip says recording needs
  someone practicing.
  Neither notice can be dismissed while nobody practices, and the
  people not read are named then over anything that fails later, so the
  words always lead to it. A take that couldn't be saved stays its
  recorder's: said with their name ("Couldn't save Alex's take recorded
  along with Harbor Road.") once someone else practices, and gone when
  they're removed, never saved for them after. So does a read of their
  takes that failed. A take that couldn't be saved, stopped with
  Record or as its song is left, is said in the library's notice, Try
  Again saving the same take, with what to do for why: its song's
  folder gone (put it back), the library's drive disconnected (connect
  it), the library's drive full, named ("“Backup”, the drive your
  library is on, is full"), with Open Storage Settings for the Mac's
  own or "Open “Backup” in Finder" for another, or a folder that can't
  be changed, named ("Harbor Road's takes folder"), with Show in Finder
  and the steps the practice history's screen gives: Get Info, turn
  Locked off, click the lock, give yourself Read & Write, Apply to
  enclosed items. A take
  that can't be deleted says the same, beside the takes. A take's
  recording is saved, then its row in the practice history, and
  deleted the same way round: Delete (the trash icon, drawn in the
  text's color) moves the recording to the Trash, then removes the row,
  and Edit › Undo puts both back, the row first; one the Trash lost
  meanwhile isn't listed again ("Couldn't put the take back: its
  recording was deleted from the Trash."). On a drive with no Trash,
  as a network drive may be, Delete asks as Finder does ("Are you sure
  you want to delete “Take 3”?", "“Take 3” will be deleted
  immediately. You can't undo this action.", *Delete* and *Cancel*),
  then deletes the recording for good, with no Undo. A recording that
  can't be moved for a reason no check names says so with Show in
  Finder on it, where Finder's own Move to Trash says what's in the
  way ("Couldn't delete the take's recording. Click Show in Finder and
  move it to the Trash there: Finder says what's in the way. Then
  delete the take here."), never a free-space check that can't help.
  A take that can't be played says so
  in one shape, as the app's problems look, with what to do: one whose
  recording has gone from the song's folder ("The take from Dec 28,
  2026 at 9:41 AM can't be played: its recording isn't in Harbor Road's
  folder. It may be in another copy of your library, or still being
  copied or synced: click Try Again once that's done. Otherwise,
  delete it."), with Try Again and Show in Finder, which shows the
  song's folder; one whose recording can't be read ("…its recording
  can't be read. If it's still being copied or synced, click Try Again
  once that's done."), with Try Again and Show in Finder, which selects
  the recording. VoiceOver hears each button with its take ("Try Again
  for the Take from…"). Each has Delete; a missing one's asks first, as
  the practice history is one for every library: "Delete the take from
  Dec 28, 2026 at 9:41 AM?", "PracticeKit stops listing it, here and in
  any other copy of your library. If its recording turns up later, it
  stays where it is but isn't listed.", which its Delete's help tag says
  too. A take
  saved as the practice history closed, on a failed save, waits to be
  listed until it opens again: Quit opens it and lists the take first,
  and asks only if that fails ("A take isn't in your practice history
  yet", "If you quit now, the take recorded along with Harbor Road
  leaves PracticeKit for good: its recording stays in the song's
  folder, but can't be listed again. Click Try Again to open your
  practice history and list it.", *Try Again*, *Quit Anyway*, and
  *Cancel* until Quit has ended what it ends; "Two takes…" for more).
  A practice history opened by Start Over knows neither its song nor
  who recorded it, and the banner says so, with *Show in Finder* ("A
  take you recorded before starting over won't be listed. Its
  recording is still in its song's folder: click Show in Finder to see
  it, then press Space to listen."; "Two takes…"); another library
  chosen opens the same practice history, which lists it. A take saved
  as its song went to the Trash is said in an alert, as its screen
  went with the song ("The take went to the Trash with its song.",
  "The take recorded along with “Harbor Road” was saved in its song's
  folder as the song went to the Trash. Click Put Back to bring the song
  back, and the take is listed with the rest. Or put it back later from
  the sidebar's Trash, before you quit.", *Put Back*, the default, which
  puts the song back, and *Cancel*), and listed once the song is back
  while PracticeKit runs: put back, or dragged back in Finder and found
  by the library's next read. Quit asks about one still waiting whose
  song the Trash still holds, as quitting loses its row ("A take waits
  for its song in the Trash", "If you quit now, the take recorded along
  with Harbor Road won't show in PracticeKit again: its recording stays
  in the song's folder, in the Trash. Put Harbor Road back from the
  sidebar's Trash first, and it shows with the song's takes.", *Cancel*,
  the default, and *Quit Anyway*; "Two takes…" for more), never about
  one whose song is gone for good, the Trash emptied in Finder, as
  nothing could bring it back. It offers no Put Back of its own: Cancel,
  then Put Back in the sidebar's Trash, does it, and Quit would
  otherwise wait on the folder's move. Choosing another library
  doesn't ask, as the take waits on while the app runs. Removing
  someone asks first, with the caution badge, naming what goes and
  counting their takes in every song ("Sam's practice history, goals,
  setup of each song, settings, rigs, pedals and 12 recorded takes are
  deleted from this Mac, and can't be brought back. To keep Sam's recordings, close Settings, then choose
  File › Who's Practicing › Sam and File › Share Practice Report.
  Select “Days I Choose”, set From to any day before Sam started, and
  click Save Report."; "recorded takes", uncounted, when the practice
  history can't count them; the steps left out when they recorded none; they
  start by closing Settings, where Share Practice Report is dimmed,
  and set the report's span, as the sheet opens on Last 7 Days, which
  would keep only those days'), and deletes their takes of
  every song outright, never to the Trash, once any still being saved
  are (ten seconds at most). The journal keeps the people removed, and
  when, on record for good, and each time the library opens deletes
  any takes of theirs found since (a song dragged back from the Trash,
  a folder that couldn't be opened, a take saved after they went), but
  only those recorded before their removal: someone restored on another
  Mac under the same ID may record into a library shared with this one.
  Each take goes by its file's date, which is when it stopped; a folder
  of theirs that can't be read, which may be for a moment, keeps all of
  theirs in that song until the next opening. A
  deletion that couldn't finish says so after the removal, with Try
  Again, and goes on the next time the library opens, said in two
  lines at most, as a banner is read at a glance: "Sam is removed, but
  PracticeKit couldn't reach your library to delete their recordings.
  Connect its drive, or put its folder back, then click Try Again.", or
  "Sam is removed, but their recordings of “Harbor Road” couldn't be
  deleted. Click Show in Finder, then in File › Get Info turn Locked
  off and give yourself Read & Write on the folder. Then click Try
  Again." (*Show in Finder* selects Sam's folder of its takes: the Get
  Info steps in brief, as either keeps a folder's takes from being
  deleted); nothing is deleted while the
  library's folder isn't there. Once every take of theirs is deleted,
  their name goes from the record: one found after that can't be
  deleted is said as "A removed person's recordings of “Harbor Road”
  couldn't be deleted." (or "PracticeKit couldn't reach your library to
  delete a removed person's recordings.").
  Moving a song to the Trash takes every take of it, whoever recorded
  it, and says so (*Moving a song to the Trash*).
- No profile lock for now. Open question: with no lock, anyone can open the
  Teacher profile (see *Open questions*). The Add and Edit sheets say so
  under Role, whose choices are *Student* and *Teacher* alone, with what
  the chosen one does on a line below, reports and replies among it ("A
  teacher reads each student's journal here and comments on it, and
  keeps a journal too. A teacher on another Mac needs no one added
  here: the student shares a report, and the teacher sends a reply.
  Anyone using this Mac can switch to any person."; "A student
  practices and keeps a journal, which a teacher here can read and
  comment on."). Only Edit adds "Changing the role keeps every journal
  entry and comment already written.", as someone new has written
  nothing. The line is as wide as the form, so nothing moves as the
  role changes.
- **Online lookups** (#39, #10): each person chooses whether PracticeKit may
  look up missing artwork (Apple's iTunes Search, itunes.apple.com) and
  lyrics (LRCLIB, lrclib.net). They're asked the first time they're chosen,
  with both off until they say yes (*Leave Both Off*, or *Turn On Both*, which
  once a switch is changed keeps what is set: *Turn On*, or *Done* with
  both turned off again; so Return always answers, and never turns on what
  was turned off. "No name or account is sent"), and can change it in
  Settings ›
  General, which shows the choice of whoever is practicing: with more
  than one person, named in its header ("Online, for Sam"), General's
  first section saying for both whose they are (*Settings*). A song with no
  lyrics offers *Look Up Lyrics*, which looks up that song only, once,
  and leaves the setting as it was, saying so when lyrics are off ("Look
  Up Lyrics asks lrclib.net, a free lyrics site, for this song only…":
  "lyrics alone" read as words without chords, and LRCLIB means nothing
  to a novice). Lookups send only the song's own details
  (artist and title to Apple; title, artist, album and length to LRCLIB) and
  a User-Agent naming the app; no key, account or anything about the person.
  Allowed, cover art is filled in for songs with none in the background, one
  ask every few seconds; a song Apple has nothing for waits a month, and art
  comes only from Apple's image servers, made anew as a picture chosen is
  (*Choose Artwork…*), never kept as the server sent it. It is written
  in the song's turn, as a cover chosen is, and only where the song still
  has none: artwork chosen while the lookup asked stays. Allowed, lyrics
  are looked up on their own when a song's lyrics show none: once a
  visit, never before its lyrics were read, nor once a person removed
  them, and not for a song whose file names no artist, which only *Look
  Up Lyrics* says. Lyrics
  kept since the song opened without them (in another window) show in
  place of any looked up.

## Screens

### Play

Three tabs.

**Rig.** Drawn as hardware:

- **Pedalboard:** a railed board with patch cables. *Guitar in* (input level
  and meter), then stompboxes in their own finishes: Gate, Drive, Echo
  (delay), Room (reverb). Each pedal has an LED, a single row of knobs at the
  same height on every pedal, a name plate, and a plain footswitch with
  no word on it, as on a real pedal: the LED shows whether it is on,
  with "On" or "Off" beside it. Its help says what pressing does ("Turn
  Drive Off", "Turn Drive On"); VoiceOver reads a checkbox, "Drive
  pedal, checked".
  Under the board, what each does in a beginner's words ("Drive adds grit,
  like an amp turned up loud."). The meter is labeled *Guitar in*; the
  guitar's input, where there's one to choose, sits beside it where the
  window holds both, else under it, so a person finds the jack the
  guitar is in by choosing one and watching the level move.
- **Amp stack:** a tolex head with handle, a gold control panel (Gain, Bass,
  Middle, Treble chicken-head knobs, input jacks, jewel light, power rocker)
  over a cabinet with grille cloth and corners. Below it: *Cabinet*,
  *Microphone* and *Guitar volume*.
- **Knobs** turn by clicking or dragging around them (absolute angle; fully
  left is 0, off), scrolling, or, with Full Keyboard Access on, the keyboard
  (arrows ±0.5, Page Up/Down ±2, Home/End): Tab reaches them only then, as
  it does the Mac's own sliders, so none takes focus as Play opens. Each knob shows its value (0 to 10) under its name, and is
  an accessible slider. *Show knobs as sliders*,
  beside the rig's heading, changes every control, for the person
  practicing.
- **Rigs A–D** and *Save as new rig…*. **Sound comes from:** *PracticeKit's
  rig* or *My pedal's sound* (pass-through for a hardware modeler such as the
  Dual Stomp Lite; the board dims).
- Delay and reverb run after the amp in the engine, whatever their position
  on the board.
- The rig plays the input chosen in Settings (an interface's input 2, say)
  alone, centered, as a guitar amp is mono. A stereo pedal or modeler in
  inputs 1 and 2, chosen as *Stereo Pedal*, keeps its stereo
  through *My Pedal's Sound*, its left and right as it sends them; the
  amp, its looper, the tuner and takes hear its two sides folded to one,
  their average. The meter shows the louder side, so one side clipping
  shows yellow however quiet the other.
- The rig comes first on the page, under playing and the sound's source;
  *Play along with* and the looper follow it.

**Play along with:** nothing, metronome, drone in a key, drum groove, a song
with the guitar part off, looper. The drone says what it is for, and that
it sounds the fifth too (it plays root, fifth and octave): "The drone holds
a home note and its fifth. Choose the home note of the key or mode you're
playing (G for G Mixolydian), then play a scale over it slowly and hear how
each note sounds against home." A groove's row is *Style*, not a second
*Groove*. *Turn Amp On* turns the guitar on through the rig, and *Turn Amp
Off* off, one verb flipped (*Turn Sound On* and *Off* when the pedal's own
sound passes through); the amp's pilot light is lit, amber, only while it
is on. An input that can't be heard says so in the note at the top of
Play, under the row of Turn Amp On and the level, with the page's width
to itself, in words that fit a guitar cabled in and a microphone alike:
"No sound input is connected. Connect your guitar or a microphone to
your Mac, choose it in Sound settings, then choose Turn Amp On.", beside
*Open Sound Settings*; and once it stops after Play started it, "Your
guitar's sound stopped. Check that your guitar or microphone is still
connected, then choose Turn Amp On.", each naming the button that starts
it again as it reads then (*Turn Amp On* or *Turn Sound On*). One not
allowed the microphone says so beside *Open Privacy Settings*. Sound
devices that change while it plays, input or output (headphones or an
audio interface plugged in or out, AirPods connecting), stop it: the
note says so in the top button's words, "Your Mac's sound devices
changed, so the amp stopped. Choose Turn Amp On to play again.", and the
looper pauses with it in the same words. Nothing turns the amp on again
by itself: through the Mac's own microphone and speakers it would howl,
so where that microphone is the input now the note says "…Put on
headphones, then choose Turn Amp On.", the headphones line showing under
it. An input that stops by itself, one unplugged with no other change,
keeps the sentence above. VoiceOver hears the note's sentence as the amp
stops by itself, as the note shows at Play's top, out of its place, and
on another page not at all. Free play isn't practice unless counted: "Time here isn't logged as
practice unless you count it when you stop." under the button, and after a
stretch of it *Count this as practice* and *Start today's session*.

**Metronome** (also used in sessions and the song player):

- Start/Stop, beat lights told apart by shape as well as color: an accent
  a larger amber light, a strong accent larger still and marked ^ as a
  score marks one, a normal beat blue, a silent beat an empty dashed
  ring. Unlit, each is dimmed but keeps its color and is outlined in
  gray, so it stands out from the window at 3:1 whatever its color; lit,
  it is full and ringed, the only ring a light has, so a ring never
  means two things nor looks like the focus ring. A gap
  parts the bar's groups, a new one starting on each accent after beat 1,
  so 7/8 as 2+2+3 shows as two, two and three lights.
- BPM 30–240 with − and +, *Click Slower* and *Click Faster* a BPM at
  a time ("Click 1 BPM slower"), slider and *Tap tempo*. A tempo from a
  song or a step outside that range is kept true, never rounded to it: below 30
  BPM (a 92 BPM song at a quarter of its speed is 23) the click plays
  twice a beat, three times in 6/8 and 12/8 (a dotted quarter's
  eighths), and above 240 every other beat, each bar's first always
  among them, and the bar and the window say so in those words ("Click:
  23 BPM, twice a beat"), never "in eighths", which a beat of 6/8 isn't.
- Time signature: 2/4, 3/4, 4/4, 5/4, 6/8, 7/8, 12/8 (a slow blues or
  ballad). Changed while it clicks, the bar carries on from the next
  click, never a beat early or late: the beats already played stand,
  the next keeps its place in the bar where the new bar has that beat
  (beat 2 of 4/4 is beat 2 of 3/4), else the next bar starts there (beat
  4 of 4/4 becomes the 1 of 3/4), so the gap click's bars stay where
  they were.
- 6/8 and 12/8 are counted as musicians count them: beats of a dotted
  quarter note, two or four to a bar, each three eighths, so the tempo is
  in dotted quarters and the lights show the beats. 7/8 counts eighths. A
  line under the tempo says which.
- Clicks: 1 to 4 per beat, whatever note gets the beat (subdivisions
  softer). Choosing 6/8 or 12/8 sets 3 per beat, its eighths; leaving
  them, 1.
- Per-beat emphasis (strong accent, accent, normal, silent), set by
  clicking a beat's light, each click a level quieter and silent back to
  the strong accent, with presets in a segmented control (*Emphasis*):
  *Accent on 1*, *All Even*, and the backbeat alone in the meters that
  have one (*2 Only* in 2/4, *2 and 4 Only* in 4/4), which says what it
  is and what to do, by the meter: "The backbeat, where a drummer's snare
  usually hits: tap your foot on 1 and 3, and the click answers on 2 and
  4." (in 2/4, "on 1, and the click answers on 2"), then that the
  count-in clicks every beat first, so 1 is heard, or with no count-in to
  set one. The groupings
  musicians count an odd meter in have a row of their own (*Groups*),
  under the time signature and only in the meters that have them, so the
  Emphasis row keeps its size whatever the meter; each accents its groups'
  first beats: 7/8 as *2+2+3*, *3+2+2* or *2+3+2*, 5/4 as *3+2* or *2+3*.
  With every group's start accented a player can lose where the bar
  begins, so a grouping makes beat 1 a strong accent: as loud as an accent
  and higher still (the hi-hat brighter; the spoken count says "one" as
  loud as an accent). The rows show the preset the beats match, and none
  when they were set by hand. Under the lights a line says what clicking
  one does: "Click a light to change its beat: strong accent, accent,
  normal or silent."
- Click sound: click, woodblock, hi-hat, spoken count; its volume a
  slider between a quiet and a loud speaker. Count-in: none, 1 (the
  default, a bar to come in on) or 2 bars. It plays every click the
  rhythm plays and the beats it leaves silent, the first accented and any
  the bar accents, each as strongly as the bar, so a grouping is counted
  in as it is played; it adds
  clicks, never holds one back, so a click a step starts, or one given
  back, sounds from its first beat. The song's own click, on its found
  beats, never counts in.
- Gap click (2 bars on, 1 silent). Speed trainer: +N BPM after M clean runs
  in a row, up to a cap the user sets. It never steps up on its own: after
  each run the person presses Clean or Miss (Return or Delete, or a pedal,
  as in a session), and a miss holds the tempo. The trainer's runs are
  played to the click the person starts, so a press in the count-in of
  any Start or ⌘K, or of a lead-in, counts nothing, dropped and silent,
  none of the run having been played; a step up of the tempo doesn't
  count in again, so the next run's press counts. One in the count-in
  of a click given back after a sound, or let go as a song pauses,
  comes after a run, and counts. A press after a rest and a restart is
  dropped too, as the restart counts in. Click volume.
- With a song it can follow the song's beat grid (issue #2).

**Saved rigs and songs:** the person's rigs with contents and use counts; per
song, a rig for each section; per song, switching *Automatically, by
section* or *With my pedal*, a choice the player's *Rig changes* row
offers only once a section has a rig, as it means nothing before. All
are each person's own, kept with their setup of the song: a section's
rig is theirs, while the section itself is the song's, everyone's. A
part marked inside another plays its own rig; one with none (*Keep*)
leaves the rig of the section around it on, and coming back to the rig
already on changes nothing, so a hard bar inside a chorus switches
nothing mid-phrase. Saved or suggested, the innermost section with a
rig plays it, a suggestion's inside a saved section too, and the Play
window names the rig coming next, a part's end as well as its start:
"Chorus coming: B, Crunch" as the chorus starts, "Back to B, Crunch
after Hard bar" as a part inside it ends, the chorus playing already.

**Pedal:** connected devices (Dual Stomp Lite, page-turner pedal, MIDI
footswitch) with status; what each footswitch does (previous/next rig, rig A–D,
tuner, *Clean* or *Miss*, named as the session's buttons are, play/pause),
headed "What each pedal does", here and in the sheet Play's *Pedals…*
opens, titled "Pedals" as every sheet is. They are the person
practicing's own: with someone else practicing here, the header says
whose ("What each pedal does, for Sam"), and the first line how to
change another's ("Everyone chooses what their pedals do. To change
someone else's, choose them in File › Who's Practicing."), above the
list, not in a footer under its fifteen rows. A pedal someone else set
up does nothing for the person practicing, so its press is said, once
each time someone is chosen, in the window's notice: "That pedal is
Ana's, not Sam's. Choose what it does for Sam in Settings › Pedals.",
or, for a page turner's key, named and said to be a pedal, as a
keyboard's own key can't be told from a page turner's, "Page Down is
Ana's pedal, not Sam's. …". It names whoever set it up as they are
named when it is pressed, never someone removed since, nor by an
earlier name. The note is Sam's: choosing someone else
takes it back. MIDI is listened to from the start whenever anyone's
pedal is a MIDI one, so a press of someone else's is heard too. A key
pressed with ⌘, ⌥ or ⌃ is the keyboard's, and says nothing.
How to assign one comes first too, above the list:
"Press Assign…, then the pedal. A page turner's key works too; Escape
cancels." Each action's row says its pedal under its name ("CC 64,
channel 1", or *Not assigned*), beside *Assign…* (*Cancel* while waiting)
and *Clear*, always there and unavailable while nothing is assigned, so
the buttons keep one column. A device that sends nothing the Mac can hear
is reported plainly, in that action's row where its pedal would be named,
and to VoiceOver, and can still be the sound source or audio input.
A MIDI pedal's press is a note on, a program change, or a controller
rising to 64 or more from up: it comes up again only once it falls to
40 or below, so a half-damper or expression pedal resting near its
middle, its values wavering across 64, doesn't press over and over; the
same value of 64 or more sent again after a quarter of a second with
nothing between is a press too, as some footswitches send only their
"on"; each device's controllers are its own, and all come up as
devices connect or go; a device's Reset All Controllers brings up its
own controllers on the channel it is sent on. A
latching footswitch, "down" on one press and "up" on the next, works
on every other press, so under how to assign one the pane says "Set a
MIDI footswitch to momentary: a latching one works on every other
press."

**Looper** (#124), under a disclosure at the page's end, closed until
opened (then kept open, for the person who opened it), as most visits to Play are to play through the
rig, its header *Looper: on* while it runs, so closing it can't hide a
loop that plays. It opens with what a looper is for ("Record a few bars
of chords, then play over them as they loop."), then its labels in a
column of their own, as a Mac form's: *Keep time with*, *Tempo*,
*Length*, *New layers* (*As You Hear It*, or *Guitar Only, No Amp*: the
raw input, before the gate, amp and cabinet, which "Without Effects"
hid, since a guitarist hears pedals in "effects" and expects the amp
kept). *Start Looper* keeps time with a drum groove or a click
playing inside the rig's own engine, so the backing, the guitar and the loop
share one clock and stay sample-locked (the Metronome window stays separate;
starting the looper stops any Play Along). *Record* starts on the next bar
and lasts 1, 2 or 4 bars; *Overdub* adds a layer from the next loop start;
The status line says what it waits for: "Waiting for the next bar…"
before the first loop, "Waiting for the top of the loop…" before an
overdub. *Undo* takes the newest off, or, during an overdub, armed or recording,
cancels it, as on an RC or a Ditto; *Clear* empties it. Where the four
don't fit side by side, as on Play at the smallest window, *Stop
Looper* takes a line of its own under the others. VoiceOver hears
it begin recording ("Recording") and each layer it finishes ("Looping 1
bar, 2 layers."), as the person, playing, can't read the line that says
so, and an overdub cancelled ("Overdub cancelled."), which changes no
count; Undo's and Clear's other changes, the person's own presses, it
doesn't. Turning the amp off
(Space on Play, or the bar's *Turn Amp Off*), or the amp stopping as its
input goes, pauses the looper with it, "Looper: paused": its layers are
kept and play on from the loop's top as the amp comes back on, while
a layer armed or being recorded, which the guitar no longer reaches, is
left out. The pause says why in the top button's words, what it kept,
and how to go on: turned off, "Paused while the amp is off. Your 2
layers are kept. Turn the amp on to keep looping." ("…the sound…" with
*My Pedal's Sound*; "The layer you were recording was left out. Your
other 2 layers are kept." when one was; "…to record." with none kept), over a button that does
what the top button does, under its title (*Turn Amp On*). A rig that
can't play says its problem and what puts it right in the words of
Play's note, out of sight at the page's top, over buttons of its own:
the one that opens the settings that put it right, where there is one,
and *Turn Amp On*. "Paused: your guitar's sound stopped. Your 2 layers
are kept. Check that your guitar or microphone is still connected, then
choose Turn Amp On."; "Paused: PracticeKit isn't allowed to use the
microphone. Allow PracticeKit in Privacy & Security settings, then
choose Turn Amp On." over *Open Privacy Settings*; "Paused: no sound
input is connected. … Connect your guitar or a microphone to your Mac,
choose it in Sound settings, then choose Turn Amp On." over *Open Sound
Settings*; after the devices changed, "Paused: your Mac's sound devices
changed. … Choose Turn Amp On to keep looping." (or "Put on headphones,
then choose Turn Amp On."). VoiceOver hears it as it pauses
("Looper paused: the amp is off. Your layers are kept."; "Looper
paused. Your layers are kept." after the amp stopped by itself, queued
behind Play's sentence, which says why), and each time
the amp can't start, from the pause's button, Play's or Space, its focus
moves to the pause's sentence, which says why now; the keyboard's stays
on *Turn Amp On*, which every pause shows. *Stop
Looper*, a Play Along, or leaving Play stops it as a hardware looper's
Stop does, keeping its layers: out of the rig, "Looper: stopped",
"Stopped. Your 2 layers are kept: Start Looper plays them from the top.
Clear them to change the tempo or length.", which says why *Keep time
with*, *Tempo* and *Length*, locked to the loop, are dimmed; Stop during
an overdub ends it there and keeps
it with them, as a looper punches out, the rest of its pass silent, for
Undo to take off once it plays again, while Stop as an overdub waits for
the loop's top cancels it and says nothing of it, as nothing was
recorded. As Stop Looper's row goes, the keyboard's focus goes on to
*Start Looper*, in its place, as it does after a stopped looper's
*Clear*, and VoiceOver's to the stopped sentence. Stop as the first
loop records leaves the looper off, as a
loop not yet its length can't loop, and says so, on screen under *Start
Looper* and to VoiceOver, until the next Start: "Stopped before the
first loop finished, so nothing was kept." *Start Looper* plays the
layers kept on from the loop's top, as a
hardware looper does (the drums' bar starts there too), and *Clear*
beside it lets them go, with no confirmation: Edit › Undo Clear Looper
puts them back, stopped, at the tempo, length and groove they were
recorded to, until the looper starts again or Play is left (Redo
clears them again); nothing recorded goes without Clear, but for
choosing someone else to practice, as what one person played isn't
looped for another, which no Undo puts back. A looper whose amp can't start stays
as it was, saying why under *Start Looper*, where it was pressed, the
page scrolling to show it where it comes in below the window's foot, with
the button that puts it right ("PracticeKit can't hear your guitar: it
isn't allowed to use the microphone." *Open Privacy Settings*), as
Play's note at the page's top is out of sight from there, and VoiceOver
hears it, "Looper can't start." and the sentence, at each press: it
never shows *Recording…* with nothing playing. The guitar is recorded as
heard through the rig, or without its effects. The looper runs at the
input's rate, as it records the input's samples one for one (the engine
converts what it plays for the output), and its drums' bar is made at
that rate too. Where Start Looper, or the amp coming back on, meets an
input at another rate than the kept layers were recorded at (an
interface plugged in at 44.1 kHz), the looper is made anew at the new
rate, and says why its layers went, on screen and to VoiceOver, until
Record: "The new sound device runs at another rate, so your layers
can't play at the right speed and pitch: record them again." Captured guitar is placed by host time, back
by the input and output latency; as the amp comes back on, or the rig is
rewired, capture starts afresh from the guitar played then, leaving out
what reached the looper as the engine stopped, which would land late and
shift every later layer; tempo and length lock once a loop exists.

### Today

- **What do you want to work on?** A song, drills, or both; nothing chosen
  is no plan.
  - *Song to work on today* (optional): the whole widget, including its
    cover art, opens a picker of every playable song and its sections, whose
    Done waits until one is chosen; a double-click chooses, as in a Mac
    chooser. With none that can play, the widget
    says why and offers *Import Songs…*, and that drills need no song. Time
    counts toward that song only. *Remove Song* goes back to drills only.
    A section chosen follows the player, this window's or another's:
    renamed or moved, it is chosen as it stands; removed, the whole song
    is chosen instead, and the plan follows. A plan that started as its
    section was removed in another window doesn't start: "Chorus was
    removed, so today's plan now works on the whole song. Click Start
    Session to start it."
    When one of the song's sections has held a tempo step or more above
    the whole song on their latest days in the last 90 days, a line under
    it says so and what to try: "Chorus is up to 72 BPM; try the whole
    song at 68." Section work lifts a section while the song's line stays
    flat, and the next step is the whole song a step faster. A tempo held
    longer ago than that isn't where the song is now, as it isn't where
    it was left off.
  - Drills: *Warm-up* (today's exercise); *Scale*, the next on the path or
    one chosen (*Choose Scale…*, also in the Session menu with *Choose
    Changes…*, opens a sheet with both). The sheet fits the
    smallest window without scrolling (only a mode's advice beside the
    song's scale makes it taller): the one-click choices first, the
    song's scale and the path's next; then, labels ending on one edge as
    a Mac form sets them, the home note in two rows of six,
    a black key with both its names (D♭/C♯); under one *Type:* label,
    *Scales* or *Modes*, chosen by segments over one list of radio
    buttons, so the type is one choice that arrow keys and VoiceOver move
    through, each with what it is, a mode by the note it changes on that
    home ("G major with F, not F♯"); switching back returns to the type
    last chosen there, a description in plain words on the home chosen
    ("Minor pentatonic plus the blue note, E♭, between D and E."); the
    shape by its number and frets, up the neck, under *Box:* for the
    minor pentatonic and the blues and *Position:* for the rest ("1
    (5–8)"), each said in full on hover and to VoiceOver ("Frets 5 to 8,
    box 1"), the
    open position left out where a numbered shape plays its notes (F♯ major
    pentatonic's position 1); and
    what is chosen, with its notes, how a mode reaches its parent key's
    notes and why a black-key home is written as it is, for any scale
    ("Written C♯, not D♭: D♭ minor would need a double flat."), a mode's
    major or minor named as the sheet writes it where the mode spells
    home the other way ("D♯ minor (the same as E♭ minor) with E, not
    E♯"); where it is, as the step's header says it ("A minor
    pentatonic: box 1, frets 5 to 8"); *Hear A Minor
    Pentatonic* plays it, a mode after its home's major or minor (*Hear
    G Major, Then G Mixolydian*, as everywhere), over a steady home
    note, following each change of choice.
    *Chord changes*, the song's own or two chosen chords, which
    need no song (*Choose Changes…*); *To* offers only chords that sound right
    with *From*: both in one major key (with its relative minor's V, V7 and vii°),
    a seventh chord and the chord a fourth up, or two of a blues' I, IV and V. Turning on chord changes with no song
    asks for the two. Each is a sheet, like the song picker: Return
    chooses, Escape cancels, and VoiceOver reaches every pop-up button.
- **How long do you plan to practice?** 5, 10, 15, 20, 30, 45, 60 minutes or
  Other (5 to 180). Nothing is preselected; *Start session* is disabled until
  something to work on and a length are chosen.
- **Your N-minute plan** ("Your 2-hour plan" for whole hours, a length
  standing alone; set against the whole, as a sitting's heading is, a
  length stays in minutes) is built from exactly what was chosen, with the
  method's steps around it (see *The method*), shown as tiles as wide as
  each step's share of the time: its minutes, its name, what it works on.
  Tuning takes none of the minutes chosen, which are all practice: its
  tile says "Not timed", and a plan with it says so, "30 minutes of
  practice, after tuning.", or, left with only Tune, "Only tuning is
  planned, no practice." (Session saved then says "Stopped, with only
  tuning planned.", and the journal "6:00 PM: only tuning planned on
  Morning Light.", never "0 planned"). Every tile looks alike but a break's, which is
  only outlined; a long plan wraps onto more rows. "Go over or under; the
  journal records what happened." Past 90
  minutes the plan is the first of two sittings, half the time (the longer
  half), headed "First sitting: 46 of your 91 minutes" (not "Your
  46-minute plan", which reads as the length chosen lost), and says so:
  "Over 90 minutes is better as two sittings. This plan is the first 46
  minutes; then take at least 90 minutes off the guitar, and come back to
  Today for the other 45." That note is the heading's subtitle, above
  the tiles. Segments in the heading's row, by *Edit Plan…* (on the line
  under the heading when the row can't hold them), *Two Sittings* and
  *One Sitting*, show the way chosen and change it (the Session menu has
  *Plan as One Sitting* and *Plan as Two Sittings*). One sitting plans all
  of it at once, its break nearest an hour in a real one of 20 minutes,
  saying why: "In one sitting, the plan takes a 20-minute break near the
  hour: by then focus and hands tire and mistakes creep in, and a real
  break lets the first hour sink in." Another length is split by default. Once the
  first starts, Today keeps the second for the person's return, in the
  journal with them, even through a quit or someone else chosen
  meanwhile: headed "Second sitting: 45 of your 91 minutes", it plans
  the other 45 and says only what the heading doesn't, "You've practiced
  46 minutes today." Starting the second ends the day's plan, and
  the length is chosen afresh; choosing another length before then plans
  that instead. A plan edited past 90 minutes notes the long break the
  method advises. Several shorter sittings a day (two of 30 minutes, then
  10) are ordinary: after each, Today asks for a length again and plans
  the next from it, and the day's goals and minutes add them up.
- **Edit Plan…** (also in the Session menu) opens a sheet to change the
  plan before approving it, headed as Today heads it ("First sitting: 60
  of your 120 minutes" on a long day): each step's minutes (1 to 60; Tune
  has none to change, and says "Not timed"), its place and whether it
  stays, and adding one of the method's steps or
  what's chosen. A step is moved or removed as a Mac list's row is:
  select it, then *Move Up*, *Move Down* or *Remove Step* in the row of
  buttons right under the list (⌥⌘↑, ⌥⌘↓, Delete; *Remove Step* is in its
  context menu too), or drag it to move it. That is one way to move, and
  no row has a remove button of its own, where one slip beside its −
  would take the step out. Until a step is selected, a line beside the
  buttons says to select one. The list is as tall as its steps, up to
  nine and a half rows: a full plan's nine fit whole on a 13-inch
  laptop, with no space under a shorter one, and a longer plan shows
  half a row to say the list scrolls. A window too short for the sheet
  takes rows from the list, which scrolls, so Done stays on screen. A
  step removed leaves its room, so what's under the list stays under the
  pointer. The total follows the
  edits, and Done waits for at least 5 minutes. *Reset to Suggested* goes
  back, in the sheet (at its bottom left, apart from Cancel and Done) and
  on Today. Changing what to work on or the length suggests a new plan.
  *Start Session* approves the plan; a plan never starts on its own.
  The bottom bar's *Start a Session…* goes to Today to plan one, or,
  on Today, starts the plan it shows, as *Start Session* does.
- **Today's goals:** tempo, clean streak, time or items, or in words
  (the kind named *In Words*, its field's example not a tempo, which the
  Tempo kind tracks); each
  marked *from your teacher*, *added by you* or *suggested by PracticeKit*
  (shown only when none are set and the song isn't stuck: with a song
  chosen, its hardest part 5 times clean in a row; without one, a clean
  streak of 5 on the plan's first drill, or before there's a plan, the
  first chosen: "A minor pentatonic, box 1: 5 clean in a row", which its
  reps check off). Every goal with a number reads one way, said from
  what it aims at, never kept as words: "Harbor Road, Verse: 5 clean in a
  row at 80 BPM", "A to D: 8 clean in a row", "20 minutes of practice".
  Check off, add, remove. A tempo or a
  clean streak is for one thing today can work on (the song or its part,
  listed first, a scale, a chord change), and only its reps count: a tempo
  goal is met by 5 clean in a row at that tempo or faster ("Harbor Road,
  Verse: 5 clean in a row at 80 BPM"), a streak by that many clean in a
  row; cold runs don't count toward either. A tempo goal on a song with
  no tempo yet is typed as a percent of full speed, the share kept, with
  a sentence under the field saying why and pointing to Set Tempo… for a
  BPM; it reads as a BPM once the song has a tempo. A run in a row is back to
  back in one step over the same of the song, as the coach and Progress
  count it: a loop or another step between ends it. A section looped in
  a step on the whole song counts for that section, not the song, and a
  plain loop for neither. Beside it, the best run so far ("best run today: 3
  of 5"). Met goals check themselves off. A teacher's goal, accepted from
  a reply, runs from the day it is taken in until its date, as "by Dec
  18" means every day until then: on Today each of those days, "By Dec
  18" beside it, its reps counted across them ("best run so far: 3 of
  5", minutes added up), and checked off on whichever day its number is
  reached. One taken in after its date is that day's alone.
- **Not moving** card when a tempo has not improved for 5 practice days, with
  advice and *Add as today's goal*. The song's tempo is its whole runs';
  a section played alone that is getting faster is the song moving too,
  so working on the chorus never reads as stuck. Only runs of a step on
  the song count, not a scale's or a drill's. A song is "moving" or
  "stuck" by the days you played it: a day counts when you marked a rep
  in a step that plays the song. A sitting with the song that only
  tuned, played scales, listened with Hear It, or played without marking
  a rep doesn't count as a day of not getting faster. A review of the
  song, in its own session or inside another song's, doesn't count
  either.
- **This week:** days practiced (full, short, rest), lesson day, and today
  ringed as Calendar marks it; a day before the first practice is blank,
  not a rest day. Beside the heading, "3 of the 5 practice days to aim
  for", the method's weekly target. A key under the days says what each
  mark the week shows means (of Full day, Short day, Rest day, To come,
  Lesson day; Today always), with "A full day is 10 minutes or more, or a
  lesson." when a practice day shows, and "One rest day a week keeps your
  streak." when a rest day does; every mark differs by shape as well as
  color, and each day's help says what it was.

### Session

- **Guidance:** the steps sit in a panel beside the main view; the current
  step is expanded with its coach. *Focus* expands the current step to the
  whole window with the step list at the side. In the toolbar it's a
  toggle, which looks pressed while Focus is on and which VoiceOver reads
  as on or off. Completed and later steps can be clicked to jump to them.
  On the session's screen the window puts its sidebar away for the
  person's own two choices, Focus and the mixer kept open, and the
  steps' panel and its coach stay where they are. Either turning on puts
  it away, even beside the other; with both off the sidebar is as the
  person left it (hidden if they had hidden it, shown if they showed it
  meanwhile, until a reason turns on again). Neither counts on another
  screen: the song's page or Import mid-session keeps its sidebar. The
  mixer kept open puts it away whatever the step shows, so nothing
  slides from a step with a song to one without; the mixer itself shows
  only while a step plays a song, and a session's mixer kept open shows
  again on the next step whose song plays. No width decides it: the layout
  follows the person's choices, not the window's width. Beside the steps
  the player never goes narrower than 240 points (the session sets it;
  the library's player has no minimum of its own), and has about 320 at
  a 922-point window. While the mixer is kept open on the session's
  screen, whatever the step shows, the window is at least the steps'
  300 points (200 in Focus), the player's 240 and the mixer's width as
  it opens (300 at first, then the width the person left it at), 841 at
  first (741 in Focus), and the sidebar's own width more while the
  person shows the sidebar beside it, so the mixer opened in a narrower
  window widens it and a step without a song doesn't narrow it again.
  Choosing Today with the mixer kept open widens a window narrowed
  meanwhile on another page, as opening the mixer there would: the room
  is the session screen's. It never grows past its screen: it grows
  right for the mixer and left for a sidebar coming in, so nothing in it
  moves, each only as far as its screen allows. A divider dragged never
  resizes the window, as on any Mac: on the session's screen the sidebar
  and the mixer each stop where the player would go under its 240, the
  sidebar never under its own 200 and the mixer within its 260 to 360,
  so the smallest window's sidebar is 219 beside the steps. The split
  view stops neither at what fits inside it: it lays its content out
  past the window's edge instead (measured 2026-12-31), so each column's
  widest is what it stops at. On a screen too narrow for all of it (CI's
  1024 points, the sidebar shown) it fills the screen, the sidebar and
  the mixer narrow to keep the player its floor, and past their own
  least the player gives up the rest. Full screen, and in full-screen
  Split View, the Mac sizes the window and the player takes what's left.
  Closing the mixer, or ending the session, gives back the width the
  window grew by, unless the person resized it meanwhile. Elsewhere the
  window's least is 760.
- **Main view by step:** *Tune* shows the tuner; *Warm-up* shows the finger
  pattern on the fretboard; *Scale* replaces the song with the scale on the
  fretboard; *Chord changes* shows the chord view; song steps (*Cold run*
  too) show the song player. A song whose separated tracks are missing
  takes no run, from a key or a pedal on any screen, even one where its
  tracks were deleted mid-session; its step
  offers Import Again… and **Play It with the Click**, so the day's main
  step isn't lost: the click starts where the song was left off
  (*Coach per step*; its full speed if it was left off nowhere), the
  person changes it in the bar, and runs count at the
  click's tempo, kept as to the click alone: "Play Harbor Road to the
  click, starting at 80 BPM.", under a metronome, with Import Again…
  still beside it. They count for the day, its minutes and the step's
  clean in a row, but not toward the song's held tempo, holding full
  speed or playing it alone: with nothing of the song playing, they
  aren't the song's, and the coach and Session Saved say "to the click
  alone", never "with the song's guitar off". Only a step that counts
  runs offers it (not *Hear It*), and it lasts until the song is
  imported again. Each later step on the song starts the click again at
  the tempo it was chosen at, as every step with a tempo starts its own,
  even after the person changed it in the bar: a tempo changed for one
  step's runs isn't carried into the next step's.
- **Timer:** the whole session's elapsed time runs in the step panel and the
  bottom bar, tuning left out, as Session saved counts it: tuning readies
  the guitar and isn't practice. So a long day's first sitting stopped
  before 5 minutes of practice is a false start, however long it tuned, and
  the day is planned afresh. Each step has its own countdown but Tune, which
  isn't timed: its row says "Not timed", as the step's page does in its
  countdown's place, and on it the bar says so, standing still as the
  session's time does, never read as stuck: "Tuning · not timed" (spoken
  "Tuning, not timed"), or, once practice has begun, "Session 12:40 · not
  timed" (spoken with "tuning"), as the title above says Tune; "Not timed"
  alone where that doesn't fit, and nothing where neither does, never cut
  off ("Not t…"). The bar shows its count of clean runs only on a kind of
  step that counts them, not on Tune, Hear it first or a break. A step that
  asks for the day's cold run, a song step or a Cold run step, shows "Cold
  run" in the count's place until that run is marked; otherwise the bar
  shows the count only where the coach does, where a run marked goes
  toward the clean in a row, and nothing where it goes toward none: a Cold
  run step once its run is marked, a scale's run from memory, a review's
  run through and its run once more, and a review that takes no more.
  While the step's song can't play, which takes no runs, neither shows
  a count or asks for a run (*Player and session bar*, above, and
  *Coach per step*). A chime marks the end of a timed step;
  nothing advances without the user.
  Tune is never paced, so never over its time, in Progress or the coach.
- **The session belongs to the window**, not its screen: while it runs, its
  clock, chime, Session menu (Pause, Previous and Next, Clean and Miss) and
  bar work on every screen, and the summary opens wherever it ends. *Focus*
  goes to the session's screen; leaving that screen leaves Focus. A paused
  session says so, with Resume; Clean and Miss wait until it runs again.
- **Stop** is always in the bar beside Pause, on every step and every screen
  (and ⌘., Session › Stop Session…, or a pedal). It asks once, "Stop the
  session? What you practiced is kept." (Stop, or Keep Practicing with Esc
  or ⌘. again; a pedal's second press stops), and keeps the time and reps so
  far. On the last step Next becomes **Finish and Save**.
- Either opens **Session saved**: first, under its title, a cold run that
  counts toward playing the song alone, as a novice rarely opens Progress,
  where it's charted ("Harbor Road: clean cold run at full speed with the
  song's guitar off, day 1 of 2."), and the last of them that the song is
  learned, "That was the last cold run needed: you can play Harbor Road.
  Play it every so often so it stays." ("now and then" read as "play it
  now", then a next step), with **Mark as Able to Play** while
  it's neither that nor Mastered, which once pressed says "Marked as Able
  to Play"; whether it stopped early ("Stopped after 7 minutes, 40
  seconds of the 15 minutes planned", the time written as Time writes
  it, or "after less than a minute of the 15 planned"; the minutes
  planned leave tuning out, as the time practiced does, so a plan of 15
  after tuning, tuned and then played through, is "15 of 15"), time
  practiced, tuning left out ("Under a minute", not "0 sec"; "12 minutes, 30
  seconds", written out as the quiz's time is, and after a run over a loop,
  "(time on loops counts)", as a student who spent the time on one lick
  doubts it counted), cold run (or a later sitting's first
  run) with its tempo against the song's full speed, and the guitar if
  it was off ("Clean at 72 of 92 BPM", "Not clean, at full speed (92
  BPM), with the song's guitar off": a clean cold run at 72 is not the same day
  as one at full speed, and a tempo alone doesn't say how far from it),
  and, slower than where the whole song was left off at a tempo held,
  that tempo ("Clean at 64 of 92 BPM; you left off at 70 BPM", after a
  break "…; the last tempo you held was 70 BPM": a clean cold run
  well under the last day's isn't a success; the coach says so too, and
  where to go from there: clean, "It didn't test that tempo: start your
  reps at 64, then 70.", as the run didn't test the tempo left off at;
  missed, "Work back up from 64."),
  most clean in a row (not "streak",
  which is the days') with what it was of, the tempo it held against
  the song's full speed, and what passes ("Harbor Road: 3 at 80 of 92
  BPM; 5 in a row passes": it takes the longest across every step, so
  a drill or a section is named, though not the session's song, and a
  count alone says neither tempo nor
  pass, "3 of 5" reads as a failing grade, and "2 to go" would be wrong,
  as the count starts again next session; past 5, the best 5's tempo,
  as Progress charts it: "Harbor Road: 8; the best 5 in a row at 70 of
  92 BPM"; only runs that could pass the step
  count, so a chorus looped in a whole-song step is none of them),
  goals met; then one question, how hard it felt: "How did Harbor Road feel at 80
  BPM?", at the tempo the song was last played at in its own step (not
  eyes closed, often played slower), "at about 80 BPM" while the song's
  tempo is estimated, as the coach says its runs, or "How did the session feel?"
  without a song. Once answered, it says what that means for next time,
  from that tempo: a step down when too hard, as the method takes off
  when it falls apart ("Next time, start at 71 BPM.": 80 less a tenth of
  Harbor Road's 92), but where the session already came down to a clean
  run under its fastest, that clean tempo, not a second step down; the
  same otherwise, as the method moves it up for passes on 2 days, not
  for how it felt ("Next time, stay at 80 BPM: 5 clean in a row there
  on 2 different days moves it up."); at full speed, what's left ("Next
  time, stay at full speed: what's left is the cold run with the song's
  guitar off."); not after a step on the song passed, whose next tempo
  the coach said. It's saved for
  the session and its song
  alike (three questions in a row, the session's, the song's and the
  lesson's, read as a form at the end of practice, when the song is
  what was worked on). Too Hard, About Right or Too Easy, as the
  segments of one control, a Mac's standard way to pick one of a few,
  which shows the choice at a glance; words alone, since a segment
  holds a word or a symbol, not both. In the control's own color, since
  hard isn't bad (deliberate practice should feel hard), and under it
  "About right is hard but
  doable: some runs clean, some not.", with "Skip it if you like." until
  one is picked, and the next-time line under that; a lesson's, "About
  right is new things to work on that you could start playing in the
  lesson." The journal reads it after what
  was played, a rating being of that, at the tempo the question asked
  about: "Morning Light · felt about right at 80 BPM" on the day,
  "6:00 PM: 20 of 30 min planned on Morning Light. Felt about right at
  80 BPM." in it, and "Lesson felt about right." A lesson is rated on its day in the journal, not here: it
  isn't practice, and is often had away from the Mac. Then Add a
  Note…. The rating and the note are saved as they change, so quitting
  with the sheet up loses neither; Done (Return) closes it, as Escape
  does; a rating left unpicked is skipped. Then the person goes
  back to where they planned it from: Today, or
  Play or the song when they came from there.
- **Interruptions never lose practice:** quitting, closing the window,
  changing the library or removing the person practicing ends the session
  as interrupted, keeping what was practiced; a session left open by a crash
  is closed the next time the library opens, at its last activity. The Mac
  sleeping pauses the session ("Paused while your Mac was asleep"). Who is
  practicing can't change mid-session.
- **The rig during a session** is part of the session, not free play: free
  play before it is kept when it starts, and playing on after it counts as
  free play from its end.

#### Coach per step

| Step | Coach |
| --- | --- |
| Song, one item | **Cold run first** (*Clean* / *Miss*), then **Clean in a row** (5 dots; a miss starts the count again) |
| Cold run | The **cold run** alone (*Clean* / *Miss*), then how it went and on to the next step ("That's today's cold run. Go on with Next Step (⌘→).") |
| Review | **Once through** (*Clean* / *Miss*); a miss asks whether it kept going and where it slipped, then **Clean in a row** (3 dots) of the part looped there |
| Warm-up, eyes-closed | Clean in a row |
| Scale | Clean in a row; a passed scale's run from memory first, judged alone (*Clean* / *Miss*, only *Feeling Tense* for help), and after it, in its review's minute or a long day's phrases, free play: no runs to mark, no dots, no count in the bar, only *Feeling Tense* for help ("Free play: short phrases of your own, each ending on home, over the drone. No runs to mark. When the minute is up, go on with Next Step (⌘→).", on the last step "… finish with Finish and Save.") |
| Chord changes | Clean changes in a row |
| Tune | The six strings and their state |
| Break | Off the guitar; cards are ready |

While the step's song can't play (the song or its tracks gone, or the
player couldn't open it), Return takes no runs, so the coach asks for
none: no cold run or first run, no run through or run once more, no
loop over where a review's run slipped or its set-up, no part missed
most to work on, nor its loop or Choose Part, no dots, and no advice
that asks for runs at the end of a line (where to start the reps, how
to play them, the rest of a passed step), the song's page saying what
to do instead. Clean and Miss, dimmed, say why: "No runs count while
Harbor Road can't play." A run through's question still takes its
answer, since no answer is a run, and says nothing of runs. The bar
shows the same, by the same rule. What was played before it stays: how
each run went and what it was played at, a pass and where it leaves the
tempo, and the days a missed cold run starts over.

The cold run is the day's first play of a song: what stuck from the last
day, which is what a teacher reads it for. The coach asks for it by the
song: "Cold run first: play Harbor Road once, before practicing it. A miss
is normal: it shows what to work on today.", or when the session is on
the chorus, whose cold run is the chorus's, the chorus and where to
come in, as its first run says: "Cold run first: before practicing the
Chorus of Harbor Road, play it once, from the bar before." A step on
one part opens with the part looped from a bar before it to a bar
after, the playhead at the loop's start, as the part missed most is. Not "before warming up on it": it comes right after the
warm-up, which warms the hands, not the song. Where a song was left
off is one rule, on Today and at a session's start alike, over 90
whole days, today's among them: the latest tempo it held clean in a
row in the last 90 days; else, held none in them, the tempo it was
last played at in them; else, after a break of more than 90 days with
nothing played, the last tempo it held, however long ago; else none.
A tempo only tried before a break is never offered: back after a
while, a player starts at what last held, not at a reach never played
clean, and the last held is said as such, since it's no longer where
they left off. Held under full speed, the cold run asks for where the
song was left off when that is a tempo held, which is what a cold run
tests (one only played asks for none): "Play it at 80 BPM, where you
left off.", or after a break "It's been a while: try it at 80 BPM, the
last tempo you held.", the song set to it as the step begins, once (a
tempo chosen after it stays, also on coming back to the song from
another screen), and **Set 80 BPM** while
the song plays at another. Once the song holds full speed, its
cold run can count toward playing it alone (*Progress*). The step sets
the player up for it as it starts, before the first note, as a novice
won't, and a cold run can't be taken again: full speed, the band's key, all of it heard (no register filtered out), its guitar off, what
was played before forgotten. The coach says so first, in place of "A
miss is normal", before a Space or a pedal plays it, and VoiceOver hears
it: "Set for today's cold run: full speed (92 BPM), in the band's key,
with the song's guitar off. Play the guitar part yourself.", the tempo
said once, "about 92 BPM" while it is estimated, as the Speed row says
it. Key has a paragraph of its own where it isn't the recording's:
where it was when the step moved it, in frets as the Key control
counts, and the capo, which the step holds with Key for the run. What
it asks of the capo is absolute: it names the shapes to play, as Key's
row does, on the person's guitar as tuned, once the song's key is
read, and never points at the chord lane, hidden by default. A capo
Tuning and Capo know moves by the frets Key moved, or to the fret an
octave from there (the lower first) where that is below the nut or
would move the band's key, keeping the shapes the person played ("Key
was up 1 fret (B♭ minor): the band plays in its own key, A minor, for
this run. Take your capo off and play Am shapes."), and the chord
lane, its "Shapes for capo 1" and Tuning and Capo show the run's capo,
so none of them disagrees with the coach. It never goes above fret 7,
or above the person's own capo where that is higher; where no such
fret keeps the shapes at the band's key, the capo comes off, Key at
the band's key without one ("… Take your capo off and play C
shapes."). Where the step holds no capo, the line names the shapes to
play behind the person's own ("… Play G♯m shapes with your capo on
fret 1."); the app knows a capo only for the visit it was set in, so
with none known it names the shapes to play without one, right
whatever capo is on ("… Play Am shapes with no capo."). Until the
song's key is read it asks only the capo's move it knows: a move that
keeps the shapes says "… Take your capo off and play the same
shapes." or "… Move your capo to fret 2 and play the same shapes.",
and a capo that comes off because only a fret too high keeps them,
"… Take your capo off: your shapes would need it too high up the
neck."; it asks nothing with none known, nor for an octave. While the
step holds Key, Key's row offers no capo: that Key is the run's. Once
the person moves Key, which ends the step's hold on it, the capo the
step still holds is said as it is, with the shapes to play behind it
at Key now once the song's key is read: "Your capo is still off for
this run, so play B♭m shapes.", "Your capo is still on fret 2 for
this run, so play Am shapes." ("Your capo is still off for this run."
until it is read). Set Up for the Cold Run works the band's key and the capo
out again on every press, from the tuning as it is then and the
person's own Key and capo as they were before the run; a capo the
person set as the step held is theirs, left on, Key at the band's key
with it, and Key's return says nothing of it; and where Key
makes up for the band's tuning or capo, why, and what the guitar does,
following the person's own tuning and capo as Tuning and Capo know
them ("Key is up 1 fret, the band's key on your guitar. The band tuned
to E♭ standard (half step down): keep your guitar in standard
tuning.", "The band played with a capo on fret 2: play without a
capo."). After the song's first
cold run that can count, which day today can be, what's left, and the
last day counted: "Day 2 of 2: clean today and you can play Harbor
Road. Day 1 was Dec 9."; then what else goes and
what bringing the guitar back costs, before it is, in words rather
than by the player's button, which can sit out of view below the song
(the coach never names a button out of view), as the "other" stem holds
everything but drums, bass and vocals: "Only the drums, bass and vocals
play: any piano, synths or strings are off too. With the song's guitar
back on, this run is practice, and won't count." Before the
song's first cold run that can count, and only then, why, the method
said once, as the set-up above it says how the run counts: "You've
played Harbor Road clean 5 times in a row at full speed. Now the test: a
clean cold run on 2 different days means you can play it.", which says
the day too. The band's key is the song's own, or Key moved by just what the
song's tuning or capo asks of the person's guitar: Tuning and Capo's
Shift the Song (a song in E♭ standard up a fret on a standard-tuned guitar, one recorded with
capo 2 down two frets without it). The hands play the band's part fret
for fret, so such a run counts as one in the band's key, and the set-up
moves Key there, not to the recording's key; the recording's would put
a guitar that was never retuned a half step sharp, or two frets low,
and ask for a retune or a capo before every day's cold run and after
it. The four reviews of the
question decided it. Every cold run says what to do on losing your place, as it can't
be played again, the last of its own lines, after the set-up and why and before
I'm Stuck and Feeling Tense, so it pushes nothing of the set-up out of view: "Lost
your place? Keep going: come back in at the
next verse or chorus, then mark it a miss.", the review's run through
saying the same ("…come back in at the next verse or chorus: the band
doesn't stop."), one phrase for one skill, and what a novice listens
for; over one part, where no other comes round, "come back in at the
next line of the Chorus". The set-up is the step's, for its run only,
and never saved: Key
at the band's key, the capo with it, the song's guitar off and the rest of the band heard
with it (nothing soloed, drums, bass and vocals unmuted and each at 25%
or more on its fader, as the mixer shows it, rounded, one under it
brought up to full), the
song's saved Key and mix left as they are. It holds on every player
that shows the step's song, one opened again on coming back from
another screen too, and drops as the step stops being current: the run
marked, another step (⌘← to Tune too), the session ended, or the app
quit. The person's own Key, capo and mix come back with nothing to write,
the guitar still off; coming back to the step before its run holds it
again, and says so once. While it holds, the mixer shows the band as
heard, and says under No guitar what that changes: "For this run only:
vocals on, nothing soloed. Your own mix plays after it.", or, for a
part under 25%, "For this run only: bass up to full. Your own mix
plays after it."; so does the
set-up's line: " For this run only: vocals on, nothing soloed."
Guitar & Other's own strip shows as saved, its Solo too, so a solo
saved can be taken off, and says "The guitar is off for this run." A
control the person changes ends its part of the set-up: Key moved is
theirs, and saved; a capo set is theirs, Key still held, and Key moved
leaves the capo held; a strip changed in the mixer brings their own mix
back with the change, the control changed alone, so what the run
alone changed of the strip is never saved, the guitar still off; No
guitar, G or Bring the Guitar Back brings the guitar back, and No
guitar or G turns it off again for the run, as the step holds it. The coach then says what changed
and that the run won't count, and VoiceOver hears it. As Key goes back
it says so, under the run's line once the run is marked, and to
VoiceOver as it happens, wherever the person is: "Key is back up 1
fret (B♭ minor), as you had it: put your capo back on fret 1.", the
key named once the song's is known. It gives back only what is still
held, the person's own Key and capo as they were when the hold began,
never worked out again: with no capo known, only if one came off, the
one line that can't name a fret: "…: if you took your capo off for the
run, put it back on."; the capo alone, Key the
person's since, "Put your capo back on fret 1."; and nothing, where
Set Up placed Key again at the person's own. It is said until the step
ends, the reps after the run marked too; a clean cold run's day and
Key's return are one announcement, as two cut each other off, and a
review's run through says Key's return with its question, or with a
clean run's rating, as the run is marked, on whichever screen. A run
with the guitar silent counts as one with the guitar off only with
drums, bass and vocals all heard: each unmuted, not left out by a solo,
and its fader at 25% or more as the mixer shows it (only the drums
soloed isn't one, nor the bass at 10%). The method's cold run is a
performance with the band, and a part turned down that far is one the
person isn't playing with.
Brought back by the person, and only then, the coach says "Guitar back
on: this run is practice, and won't count toward playing the song
alone.", with **Turn the Guitar Off**, and the checkbox below stays,
unavailable. With the guitar silent but part of the band left out too,
by the person's own mix once a strip changed, or only the drums soloed,
it says what the mix leaves out and what the run needs instead: "Your
mix has the drums soloed. Drums, bass and vocals all need to be heard
for this run to count.", or, with a part turned down under 25%, "Your
mix has the bass at 10%. Drums, bass and vocals each need 25% or more
for this run to count." (a part all the way down is "the bass all the
way down"), with **Bring the Band Back**, which holds the band for the
run again, a part under 25% brought up to full; set
up otherwise (Key or speed moved), it says what is off, Key first, and
what the run then won't count toward ("Key is up 1 fret (B♭ minor), so
this run won't count toward the 2 days.", "The song plays at 96 of 120
BPM, …"), and **Set Up for the Cold Run** sets it all up again, and
says "The song's guitar is off. Only the drums, bass and vocals play:
any piano, synths or strings are off too." once it has. Set
up so, *Record this run for your
teacher*, a checkbox (and **Record This Run for Your Teacher** in the
Session menu), arms a take of it, asking for the microphone then rather
than as the song starts: "Press Play: two bars count in, then the song
plays from the top as you're recorded." Play (Space), or Record (R),
then plays the song from the top after two bars of clicks on the
song's own click grid, timed in its own render callback, the last a
click before its first and a pickup counted as the end of the last
bar; the take records from the first click. From the top it keeps
what answers the song from its first frame; counted in to its loop's
start, or after a move, it keeps what it heard from the count-in's
last beat, the beat before the song comes in (a pickup or an early
strum on it is the part's), faded in over 10 ms, and fades out where
a loop's end cuts it. The kept beat is never after where the song
comes in: a count-in counts in to the first beat found at or after
the entry, so where that beat is more than one away (an intro with no
steady beat, a move into a stretch with none found), its last clicks
play over the song, and the take keeps from the entry, as from the
top it keeps from the song's first frame. A take stopped before the
song comes in keeps nothing (as one stopped in the count-in by
Record). Paused in the count-in, the take isn't made and stays armed,
and the next Play counts in again. Clean or Miss in the count-in, a
pedal pressed early, marks nothing, since none of the run has been
played: the press is dropped, never kept for later, the count-in goes
on, the take recording, and a Clean or Miss pressed once the song has
come in marks the run. Unlike a pause, Clean and Miss stay lit in the
menu and the coach, and the session keeps Return and Delete: dimmed,
Return would fall through to a flash card behind, or beep; the players
aren't observed, so a dimmed Clean might not light again as the song
comes in; and a count-in lasts a bar or two. The dropped press
is silent: words would cover the count-in's clicks a player comes in
on, the cold run's most of all, and as every mark is said aloud, a
press that brings no words is itself the sign. A move in the run's count-in
counts it in again, and the run is still recorded; so does a change
of the loop there (set, cleared, nudged, ], a part's Loop), to the new
loop's start where it was counting in to the old one's, else from
where the song stands, the run recorded on into the new loop's first
pass. ] and a part's Loop count in once, to the new loop's start where
they go, not again for the move there. Counted in again with no loop
where a clean run can no longer be the whole song's (what was played
with no loop since the last run counts with the rest of the song from
where it counts in, `PlayedSinceLastRun.wholeSongShare`), as after a
click on the waveform in its count-in, the coach says so under the
run's recording line, and aloud as it counts in there: "From 1:30 a
clean run won't count as the whole song. Go back to the start to count
in from the top." A miss is the whole song's however far it got.
Until the
song's beats are found there is nothing to count on: "Press Play: the
song plays from the top as you're recorded." It stops as the run is
marked, the song playing on, and is listed under the session in the
next report: a beginner grades their own Clean generously, and the
claim that the song is learned rests on this run. Only the step's own
song is armed. Another step stops a take begun, keeping it, and unarms
one waiting or still asking for the microphone, as does setting the
song up otherwise (slower, say). Nothing else says to set that up before
the first note, and a cold run can't be taken again. What a miss does is
said after one, where a day had counted: "That starts the 2 days over:
next time can be day 1.", and, a day counted or not, how to play the
reps: "Play your reps at full speed with the song's guitar still off.",
the tempo said once, in the run's line above it, and nothing of the
next cold run's set-up, as Key and the person's mix come back once this
one is marked. A run to the click alone, the song's tracks
gone, is none of this: it counts for the day, but not toward holding
full speed or playing the song alone. A *Cold run* step (*The method*) takes that one run and no other: then Clean and Miss, I'm Stuck
and Feeling Tense wait for the next step, as there's nothing left to play
in it. With the day's cold run played already (in a song step moved ahead
of it, or earlier today) it says so: "Today's cold run came earlier. Go on
with Next Step (⌘→)." The journal keeps it as a step on the song, so its
run is charted and counted as any cold run is. A second sitting the same day,
or the song's step in a later stretch, plays it warm, so it asks for its
**First run** instead ("First run: play it once, straight through. It
counts toward 5 clean in a row.", without the bookkeeping of which run
came earlier), with the same two buttons, and saves it as an ordinary
rep. VoiceOver reads the dots by what is left, as the scale gate's
count says it: "2 clean in a row, 3 to go", not "2 of 5", which reads
as a score. As Clean or Miss is marked, VoiceOver hears the mark, and
where the run goes toward the count, the count it leaves, the count the
run made, never the one the next stage starts from: "Clean: 3 clean in
a row, 2 to go.", "Miss: 5 clean in a row to go.", "First run: clean.
1 clean in a row, 4 to go."; the clean that passes the step, "Clean.
Passed: 5 clean in a row.", with what the pass means, the tempo for
next time and what to do with the rest of the step ("Try a few at 85
(misses are fine), loop the hardest bars, then end with one clean at
80."), as the coach shows them; a mark after the pass that leaves the
count short of the number, the pass standing, as the coach shows it
above the dots: "Miss. Passed: 5 clean in a row.", never "5 clean in a
row to go", which reads as the pass lost; where the coach shows a line in the
count's place, the mark alone, then that line: a review's slip held,
asking for the run once more, or five clean over a loop or another
section, which don't pass a song step. A run judged on its own is said
by what it was ("Cold run: clean.", "Run through: miss."); a review's
run once more, with what it brings as the coach shows it ("Once more:
miss. Loop the Bridge again to 3 clean in a row, then play Harbor Road
through once more.", "Once more: clean. Go on with Next Step (⌘→).");
a scale's run from memory by how it went, as the step shows
it ("Clean from memory: A minor pentatonic (box 1) stays passed.", or
the day it comes back), or, when it couldn't be saved, "That could not
be saved. Try again.", never a mark that wasn't kept, and where it
leads into free play, the coach's free-play line after it, as Clean
and Miss go ("… No runs to mark. When the minute is up, go on with
Next Step (⌘→)."). What the mark brings comes in the same
announcement, as two in a row cut each other off, as the coach shows
it: a cold run's day counted, or a missed one's "That's normal for a
cold run: it shows what to work on today." with what the miss does to
the days; on a step for the cold run alone, "Go on with Next Step"; a
run through's question; and help three misses brought ("Three misses
in a row: things to try are below."). Once it's played, the coach says how it went above the dots,
a success line behind a green check when clean, and under a cold run that
wasn't, "That's normal for a cold run: it shows what to work on today.",
since a novice rarely plays it clean and Clean's bar stays where it is; a cold run's set
apart from the count, which it isn't one of ("Cold run: clean at 72 of 92 BPM", "at full speed (92
BPM)", or "at 96 BPM, past full speed (92)"; while the song's tempo is
estimated, "about" it once, as the Speed row says it, an estimate being
off by as much as half or double: "at about 72 of 92 BPM", "at full
speed (about 92 BPM)", and so on Session Saved's lines too, its tempo
the one known now, confirmed or not since the run; adding ", with the song's guitar off" when the
guitar part was silent (the song's, always: "the guitar" alone reads as the
one in the person's hands, which a novice would turn down instead): off for playing along, muted or turned all the way
down in the mixer, or drums, bass and vocals soloed, all three heard
(each at 25% or more on its fader);
the journal keeps that with the
rep, and how far Key moved the song at any moment of the run's last
pass, said before it: ", with Key a half step up", as a run in another key isn't
the song in the band's key; Key moved just for the song's tuning is the
band's key, kept and said as the song's own, for a pass in it all
through: one partly in another key is in that key, however it ends). Under a clean cold run that counted toward playing the song alone, the
coach says so as it is marked, and to VoiceOver: "Day 1 of 2 counted.
A clean cold run on another day, the first time you play it that day,
and you can play Harbor Road.", what makes it the cold run said again,
as the praise is the line remembered and a clean run after a warm-up
on Play counts for nothing (Progress says the days left in the same
words), or on
the last day, behind a seal, "Day 2 of 2: you can play Harbor Road now.",
as Session Saved will. Until the first run after it, the heading over the dots says the
count comes next, "Next: 5 clean in a row", as five empty dots under a
clean cold run read as if it didn't count. A cold run of one part of the song (a session on its chorus) is
that part's, never the whole song's: it counts toward neither the chart's
cold runs nor the step below. The summary names it the same way and says how it went, and
so does the Journal: each song step's line starts with its cold run or
first run ("cold run not clean; 4 clean at 80–88 BPM, 1 miss": a run
not clean is a miss, the button's word, never "missed", which reads as
skipped). Those
counts are of runs over the step's own stretch of the song; runs over
anything else follow, each with its count, tempos and the minutes spent
on it ("loop 1:02–1:08: 5 clean at 70 BPM, 1 miss, 8 min", or a
section by its name), and a shared report says the same. In a step on
one part, the whole song's runs are the step's own, as the coach passes
it on them.

The review is one run through its song, start to finish, played as a
performance is: with the band, "Play Harbor Road once
with the band, its guitar off, at full speed (92 BPM): start to finish.
If you lose your place, come back in at the next verse or chorus: the band
doesn't stop.", the tempo "about 92 BPM" while it is estimated, with
**Set Full Speed, Guitar Off** as a cold run that can count has it,
Key's move said under it as the cold run's is, and given back as the
run is marked, said under the run's line until the step ends, and to
VoiceOver with what the mark brings, the question or a clean run's
rating. A play-through of another song plays where that song
was left off (the rule given with the cold run, above), never past its
full speed ("Play Morning Light once, start to finish, at 80 BPM, where
you left off. …"; after a break, "… at 80 BPM, the last tempo you held.
…"), the song set to it once as the step begins and **Set 80 BPM**
while it plays at another; today's song plays as the session left
it. A review with no song of the library's to play (none can play yet)
asks for any the person knows: "Play a song you know once with the
band, start to finish. …". Clean is what a listener would hear: "Clean:
nothing a listener would notice. Unsure? Call it a miss." A miss asks how it ended, on the same
two keys, as a page-turner pedal sends no others: "Did you keep going to
the end?", **Kept Going** (Return) or **Stopped** (Delete), with what
each means ("Kept going: wrong notes or chords, but you stayed with the
band. Stopped: you stopped, or lost your place and sat out. Came back in
at the next verse or chorus? That's Kept Going.", which the run's prompt asks
for), and no help buttons under it, which would read as answers; the
Session menu's Clean and Miss take those names while it asks, and
neither is a default button, as both are the person's call. Then "Where
did it slip?", with "More than one place? Pick the one that threw you
off most.", lists the song's confirmed sections as buttons, two of the
same name numbered in the song's order ("Chorus 1", "Chorus 2"), as the
run's line, the loop and the journal then name them too, and in
the Session menu under "Slipped In", the first nine on the keys 1 to 9;
**Skip** (Delete, as the Session menu says) passes; a song with none skips the question, one
with a single section asks too, as the slip may have been outside it,
and a run through one part slipped in it. Paused, it takes
no answer. The journal keeps how it ended and where, beside the run.
Rated, the coach says what it means: clean, "You still know Harbor
Road. Go on with Next Step (⌘→)." (a play-through's says only the
second sentence), but only when the run was the test, played as the
band plays it: with the band, start to finish (or its one part), at full
speed, with the song's guitar off, in the band's key. Clean but not
that, it names what was left out: "Clean as you played it. Next review,
play it at full speed: that's how you know you still have it.". Before
a run of the whole song, a loop on is a problem, as for the cold run:
"This run is the whole song: clear the loop first.", with **Clear
Loop**; kept going, "You kept going: that's the skill.";
stopped, "Normal: songs fade between reviews. That's what they catch." (a
play-through: "a song you're still learning"). After a miss, "Only that
first run counts. Loop the Bridge a little slower, playing into it from
the bar before, to 3 clean in a row; then play Harbor Road through once
more. Finish it even past the step's time.", counted by three dots: the
step's minutes are planned for one run, and its clock past them stays
the color of the rest, not red, until the run once more is clean; with
no part said, it says how to loop
it ("Set a loop around where it slipped: press [ a bar before it and ] a
bar after. Play it a little slower, at 83 BPM, …"), with **Set 83 BPM**.
**Loop the Bridge at 83 BPM** sets that loop: from a bar before the
part, to come in on time, to a bar after it, to play through its last
change, slower than the run by the method's *Tempo down when it falls
apart* (9 BPM at 92). It shows until the loop is on at that tempo, so a
run over one part, already looped, still slows down. The runs in the
loop are judged as any run is ("Clean: right notes, each clear, no stray
strings, in time, no stops."). Once the part holds, the dots give way to
"3 clean in a row on the Bridge: it holds. Now play Harbor Road through
once more, as you did the first time.", judged again as a listener
hears it, with **Play the Whole Song at 92 BPM**, which clears the loop
and sets the song as the run was: its tempo, and for a review the
song's guitar off (a run over one part: **Play the Verse at 92 BPM**,
its loop back on). A miss once more goes back to the loop ("Once more:
miss. Loop the Bridge again to 3 clean in a row, then play Harbor Road
through once more."); a clean one ends the step's runs ("Once more:
clean. Go on with Next Step (⌘→)."). The journal and a report say it
after the reps: "then once more: clean at 92 BPM". A learned song
whose review stopped, as the one before it did, is fading: "Harbor Road
is fading: it stopped in its last 2 reviews. Move it back to Working
On?", with **Move to Working On**, and once moved, "Harbor Road is
back in Working On." The coach, the journal and a report say the run
alike, on its own, first, in the words of the buttons that rated it:
what it played, its tempo against full speed, and the song's guitar off
(or on, where a review asked it off), then how it went ("Once through
at full speed (92 BPM), the song's guitar off: miss, stopped, slipped in
the Bridge"; "the Verse once through at 75 of 92 BPM: clean"); a miss
not answered further says "miss" alone. The coach says its tempo as it
says a run's, "about" while the song's is estimated, as the prompt did
("Once through at full speed (about 92 BPM)…"); the journal keeps no
estimate, so it and a report say the tempo plainly. The journal and a report count
only the reps after it. VoiceOver says each question as it appears,
with its keys ("Did you keep going to the end? Return: Kept Going.
Delete: Stopped."), and the run's line and what it means once rated.

Runs in a row are back to back over the same stretch: the song playing
over another stretch than the step's last run starts the count again,
without a miss, and only once a run is taken (a Clean refused while
paused changes nothing). Clean and Miss take no run while what the step
plays to counts in, the press dropped and silent, as with a run
(above): Play's or Record's bars before the song comes in, or the
click's count-in (none, one or two bars, as Count-in is set; a
lead-in's at least one) as the step's own start or a minute's lead-in
begins it, before any of the run can have been played. A count-in the
person begins (⌘K, the bar's metronome button or the Metronome
window), or a sound giving the click back, or a song on its beats
letting it go as it pauses, may come after a run played, so a mark in
it counts. A section is the same stretch however it's renamed; a loop that isn't one is the same while each edge has moved
less than a bar, so a loop nudged by a beat goes on counting and one
moved to another passage starts again. The heading says what the count
is for while it isn't the step's own: "Clean in a row: Chorus alone" for
a section looped, charted on its own line; "Clean in a row: the whole
song" for the loop cleared in a step on one part, charted on the song's;
or "Clean in a row: a loop, which Progress doesn't show" ("charted" is
a word a novice doesn't use) for a loop that isn't a section, with
*Save Loop as Section…* under the dots, so its runs are charted. A
section or a loop playing all of a part step's part counts for the
step, its heading the step's own; such a loop still offers *Save Loop
as Section…*. Saving
takes the runs played over the loop along: the step's last runs over it
count on as the new section's, and the journal marks every run over
that loop of the song as its, earlier days' too, by the loop each run
kept (an edge moved less than a bar is the same loop; runs from before
loops were kept stay as they were). A review's runs are never charted,
so there a loop's count says only "Clean in a row: a loop", without the
button (the Playback menu's *Save Loop as Section…*, ⌥⌘S, still works).
A step passes only on 5 clean in a row over its own stretch: the whole
song for a song step; for a step on one part, five clean in a row over
it, over a part holding it, or over the whole song (a section or a
loop playing all of it, as the chorus does the hard bar inside it). A
loop or another section is how to get there, not the pass: its 5 clean
in a row fill the dots, and the coach says what comes next at the
slowest of the five, on a loop "5 clean in a row on the loop at 72
BPM. Widen it a bar each side, then play the whole song at 72.", on a
section "5 clean in a row on Chorus alone at 72 BPM. Now play it from
the bar before it into the bar after, then the whole song at 72." (the
part's name for a step on one part; for a part marked inside others,
back out through each, the innermost first: "…into the bar after, then
all of Chorus, then the whole song at 72."). When 5 runs of the whole
song, at the speed it plays, take longer than a whole-song step's
minutes, the coach says so until something else is said: "5 whole runs
at 72 BPM take about 22 minutes, more than this step's 4. Loop the
hardest part to 5 clean today, then play the whole song once." A plan's
song step is short, and a step that can't pass in its time is the plan's
doing, not the student's. Once the step has passed, "Passed: 5 clean in
a row." heads the dots, with the count's own heading under it while it
isn't the step's. Under it the coach says what passing means and where
it leaves the tempo (*The method*'s tempo up), from the best the step's
own runs held over the stretch the passing run was over, and the best
held there on each earlier day, on the line Progress charts those runs
on: the part's own, a section's playing all of it, or the whole song's.
A pass on a plain loop, which no line charts, says only "That wasn't
luck."; saved as a section, the loop's runs, and the pass, are the
section's. One day's pass could be a good day, so it claims no more
than today: on the first day "That wasn't luck: 5 in a row at 80 BPM.
Pass 80 on another day and it goes up.", then "Next time:
80 BPM again."; once an earlier day held 80 or faster, "That wasn't
luck: 5 in a row at 80 BPM.", then why it steps up, naming that day:
"You also passed 80 on Monday, so next time: 85 BPM." ("yesterday" for
the day before, a weekday within the week, a date before that), never
past full speed; but when the latest earlier day in the last 90 days
held faster than that step up, a day that started lower doesn't take the
ladder down: "Next time: back to 89 BPM, where you left off."; at the
top "That wasn't luck: 5 in a row at full speed." and "Next time: full
speed (92 BPM) again." A tempo never breaks from its "BPM" across
lines. The step's size goes unsaid: next time's tempo says where it
leads. Under it, what to do with the rest of the step: reach past the
pass, then leave the hands with a clean run at the tempo passed, "Try a
few at 85 (misses are fine), loop the hardest bars, then end with one
clean at 80." ("Loop the hardest bars, then end with one clean at full
speed." at the top). A part inside others ends back out through them,
"…then play all of Chorus once at 80.", with *Loop All of Chorus at 80
BPM* beside it (*Loop From Verse Into Chorus at 80 BPM* for a part
across them), which loops it from the bar before to the bar after, as
the part's loop would otherwise stay on the part. A step without a
tempo, or whose runs aren't charted, says "That wasn't luck." With the
day's cold run due and a loop on, the coach warns "Today's cold run is
the whole song: clear the loop first.", as a run over a loop isn't the
song's cold run, with a *Clear Loop* button beside it that clears it.

Clean and Miss are Return and Delete, or a pedal. In the coach, each of
its two buttons (the cold run's too) shows its key beside it, on a key
cap ("↩ Return", "⌫ Delete"), not only in its help: a hand on the
guitar reaches for a key, not the pointer. The cap is a faint fill, not
an outline, which would read as a small button; VoiceOver skips it, and
the button's hint says the key ("Or press Return."). The two sit in a
row, or one under the other where a row doesn't fit, pinned at the foot
of the steps' panel, out of its scroll, so no line the coach says above
them (Key's move, a run for the teacher armed, a loop's warning) pushes
them out of view as the person reaches for them; a question's answers
on the same keys (Kept Going, Stopped) sit there too. What decides them
is pinned with them, right above: what counts as clean, and nothing
more, as each line pinned is one fewer of the steps above it: with the
cold run's line on losing your place pinned too, its Record went under
the row at the window's first size. That line ends the cold run's step
instead (above). The buttons sit lowest, so they keep their place as
the lines above them come and go: Clean and Miss stay where the hand
found them as the cold run is marked. A divider
sets the pinned row off from the steps above, so a line cut at the
scroll's foot reads as scrolled under it, not as the coach's words cut
short.
As the coach moves on (where a review's run slipped answered, its loop
held), the foot of the step is brought into view, so what it asks next
(Loop the Chorus, Play the Whole Song) isn't left under the pinned row.
The cold run's are Clean and Miss too: one choice, one pair of words.
Beside them, wherever they appear (pinned right above them in a
session's steps and in Focus, the cold run's included; the metronome's
speed trainer), one line says what counts in what is played: for a song and anything else, "Clean: right notes, each
clear, no stray strings, in time, no stops. Unsure? Call it a miss.";
right notes, since a wrong chord played clearly isn't clean; no stray
strings, the commonest fault of a strum. A scale's is "every note
rings, no buzz, each one even, in time, no stops", the warm-up's
"every note clear and even, in time, no stops", and chord changes',
"every string of the new chord rings (those marked × stay silent)",
the only step with a chord box to mark strings ×.

#### Struggling help

The coach offers help when any of these happen:

- **3 misses in a row:** slow down a tenth of the song's full speed
  (*Tempo down* below: 9 BPM at 92, one click; "Slow down 10%." while
  the song's tempo isn't known, never a BPM guessed from a typical
  song), make the loop smaller (2 bars around the change), hear it
  first.
- ***I'm Stuck*:** the same, plus find the cause before the next try.
- ***Feeling Tense*:** least pressure that rings, drop the shoulders and shake
  out, slow down; sharp pain, numbness or an aching wrist means stop for today.
- **No progress for 5 practice days** (shown on Today): names the clean
  tempo it is stuck at ("without a clean run faster than 84 BPM"; with no
  whole runs, the slowest section's, named: "without a clean run of the
  Chorus faster than 60 BPM"), says plateaus are normal, and says to drop
  back and rebuild: loop the hardest bars at *Tempo down* under it, heard
  first. Its goal is named beside *Add as Today's Goal*, a tempo goal on
  the song or that section ("Harbor Road: 5 clean in a row at 75 BPM",
  read as every tempo goal reads: runs of the whole song or section, as a
  loop's runs don't count toward it), and is the day's only suggestion.

*I'm Stuck* and *Feeling Tense* are buttons beneath Clean and Miss, bordered
like them, since they are actions; the help closes with *Got It*. Every
suggestion the user takes is recorded.

### Guided step views

- **Tuner:** the note of the string being tuned, spelled as the tuning
  spells its strings (E♭, not D♯, in E♭ standard), its octave going without
  saying, with the string named under it ("5th string, A"), measured from
  that string, never from the nearest note: a string still in standard is
  never in tune for Drop D or E♭ standard. *Auto* and the six strings are
  one row to choose from, the chosen one filled and underlined, each
  string numbered with its tab name ("6 D", "4 D", "1 e"), so Drop D's two
  D strings differ. Auto, the
  default, measures from the nearest string within two and a half half
  steps, so strings plucked in turn need no clicks, and names the string
  it found under the needle. Clicking a string (each shows a speaker) plays its note and
  measures from it alone, however far off the sound is, until Auto or
  another tuning: a guitar in standard tuned down to C♯ standard sounds
  nearer the next string's notes. The note rings four seconds. Heard
  through the Mac's microphone from speakers, it would read as the
  string in tune, so the tuner hears nothing meanwhile: the last
  string's note and needle clear at once, the advice reads "Listening
  again when the tuner's A ends", naming whose note rings as the person
  plucks their own beside it ("the tuner's note" once Auto or another
  tuning is chosen), and the tuner the app opens on never counts it as
  the guitar tuned; with headphones in the Mac's jack, or
  Bluetooth, taken for AirPods, or the guitar in an interface's input,
  the tuner reads the guitar beside it. Past the needle's ends the advice names
  the note heard ("This is E: loosen it down to E♭"), and the chosen
  string's own note an octave away is another string played ("This is a
  higher E: play the 6th string"); a sound near no string (a fretted note)
  shows its note and octave and is never in tune. VoiceOver names each
  string by its number and note ("6th string, D"), so Drop D's two D
  strings differ. A needle from flat to sharp, a line in the primary
  color under a cap, green in tune and orange off it, ♭ and ♯ at its ends,
  with an in-tune band (within 3 cents: past that, a fretted chord audibly
  beats) that shows, with the middle mark, only once a note is heard, so the
  idle tuner never looks in tune. In tune shows in the band, the cap and a
  green check beside the advice; the note stays in the primary color, as
  green words are too faint to read. Top to bottom: the note, the needle,
  tuning advice in plain words, never cents, naming the string's note
  ("Sharp: loosen it a little below E, then tighten up to it", as a string
  tightened up to pitch holds it; "Flat: tighten up to E"), Auto and the
  strings, then *Tuning: Standard*, which lists the ten tunings to choose
  one from, beside the pitch of A when it isn't 440 Hz (set in Settings ›
  Advanced), the guitar input on an interface with more than one (where,
  waiting for a string, the advice names the input it listens on, "Play
  one string. Listening on Input 1.", as a guitar it doesn't hear may be
  in the other), then,
  where someone else practices too, whose they are ("Using Sam's guitar
  input and pitch of A.", on the page, as the tuner open as someone else
  is chosen tunes with theirs), and *I'll use my own tuner*. The Tuner window (⇧⌘T), the
  tuner the app opens on and the Tune step are one tuner, hearing the
  guitar while any of them shows: closing one never leaves another deaf,
  and the microphone goes off as the last closes, even one closed while
  the system asks to allow the microphone. An audio interface plugged in
  or out starts it listening again on the input chosen now, its last
  reading gone, never frozen on it; with no input left it says so,
  "No sound input is connected. Connect your guitar or a microphone to
  your Mac, then choose it in Sound settings.", beside Open Sound
  Settings, and one plugged in then, or chosen there, is heard: the
  Mac's default input changing starts it again, as its engine, never
  started with no input, hears of no change of its own. Play and the
  looper, whose start the person presses, name it instead: "…choose it
  in Sound settings, then choose Turn Amp On." (or *Start Looper*).
- **Warm-up** (3 minutes, the hands, not a scale): the day's exercise from a
  weekly rotation: spider (frets 5–8, 60 BPM, two notes per click), finger
  order (one permutation per day, named by its frets, "frets 5, 7, 6, 8
  (fingers 1-3-2-4)", two notes per click, checked off when even at 60
  BPM), finger independence (one finger lifts on a click and goes back on
  the next while the others stay down), and on day 7, a Wednesday in
  every time zone, loosening and a tension check, with no click. The fretboard shows finger numbers;
  independence draws all four down, as its first step puts them, and
  rings the one that lifts with dashes on the board's own background,
  which the string stops at, "Dashed ring: the finger that lifts a
  little off its fret, then goes back down" in the key. It says
  plainly that it is not a speed test, with each exercise's own pace, and
  ends with a minimum-pressure check.
- **Scale** (one scale at a time until it passes): key, type (major, natural
  minor, major/minor pentatonic, blues, and the modes Lydian, Mixolydian,
  Dorian and Phrygian), positions (open, frets 0–4, then numbered from
  the root on the low E, as method books number them, a major
  pentatonic's also named by the minor box whose shape it is, "Position
  1, frets 2 to 5 (the minor pentatonic's box 2 shape)", as players
  call it either way, so position 1 can sit above position 3, and
  never with an open string, a box that would reach the nut played an
  octave up, A minor pentatonic's box 4 at frets 12 to 15; five for
  every scale: a pentatonic's boxes, and a seven-note scale's its major
  or minor pentatonic's box with its two other notes, one finger a fret,
  each in the box where it fits, else for a mode on the string where
  its major or minor has the note it changes, or else the first finger
  reaching back a fret or the little finger one up, never stretching a
  string across frets 1 to 5, past a novice's hand (G Mixolydian's F on
  the B string's sixth fret, not the high E's first), a box at the nut
  that would still stretch there played an octave up in its shape (F
  natural minor's position 1 at frets 12 to 16): A natural minor's
  position 1 at frets 4 to 8, B on the G string's fourth fret, and A
  Dorian's the same with F♯ a fret above each F; the
  step's header names the frets: "Box 1, frets 5 to 8.", a minor
  pentatonic's or the blues scale's position named a box as players call
  it, everywhere it is named, while a major pentatonic's stays a
  position, as players give its shapes the minor's box numbers: "Position
  1, frets 2 to 5.") on a 15-fret neck with notes outside the position faded, an
  open string among
  them a faded dot left of the nut, like the others, not a ring, which
  read as a played open string's, and which the key's one faded row names as not played
  here ("…; one left of the nut is an open string", as a home note's
  ring would otherwise read as one to play). Every neck the app
  draws names its strings at the left, E A D G B e from the low one, the
  high string lowercase as tab writes it; draws home as an orange dot in
  a ring, its shape saying it as well as its color, the key under the
  board the same, the orange darker in the light appearance, where the
  system's measured 2.1:1 against the board; draws a faded note as a pale
  dot outlined in the secondary label color (3.7:1 against the board
  light and 5.1:1 dark at its darkest pixel, 3.4:1 and 4.4:1 where it
  meets the fill, measured on the renders: little room over the 3:1 a
  mark needs, so no thinner or fainter line), where a pale fill alone
  fell under 2:1 and an
  accent outline depended on the Mac's accent color; a home note's
  faded dot keeps its orange edge; draws an open string's ring, and a
  barre's edge, in the label color for the same reason; draws a filled
  dot's digit black or white, whichever
  contrasts more with the dot as the appearance and the Mac's accent
  color draw it (white measured 2:1 on orange and 3.4:1 on the dark
  appearance's blue, black 3.6:1 on the light one's); draws a shown dot no smaller than
  8 points across its radius where the strings have room, so its digit
  reads, but never so big that a home note's ring meets the next
  string's dot; draws a dot's label, a finger or a note's name, about
  the dot's radius high, two characters a little smaller, and never
  under 10 points, where the smallest dots drew them at 6.4 and 8.8; and leaves out an inlay dot wherever it would touch a
  note, so none reads as part of one. **Gate:** up and down
  at one note per click at 80 BPM; two notes per click at 60 BPM; then eyes
  closed, relaxed and even, at any tempo; each part 5 clean in a row, and
  only runs at the part's tempo or faster count, a slower clean run
  keeping the count where it is (the how-to says so beside "start slower
  if you need to"). **Scale path:** the app's own beginner
  order; after the pentatonic boxes come the modes, most played first, each
  in a shape already known (its home's major or minor with one note
  changed: G Mixolydian is the open G major shape with F for F♯). The dots
  show *Fingers*, *Notes* or *Degrees*; a mode's changed note is a diamond,
  a shape as well as a color, and the step says how it reaches its parent
  key ("G Mixolydian is G major with F♯ lowered to F: the notes of C
  major, with G as home", wherever that sentence appears). **How to play it** says it in words: for a mode, its home's
  major or minor in the same position with each changed note a fret
  over, naming any that sits on another string ("Play C major's
  position 1 with F♯ in place of each F; the higher F♯ is on the B
  string, fret 7, not the G string's fret 11."), the major or minor
  spelled as the mode spells home, with how the chooser writes it ("D♯
  natural minor (the same as E♭ natural minor) in position 1"), or,
  where that major or minor is a shape the person passed on another
  home, that shape moved ("Play your C major (position 1), passed Nov
  20, 2 frets higher (D major's position 1), with C in place of each
  C♯."; one move, where a mode is played an octave from its major's
  shape, the octave in words: "1 fret higher (D♭ major's position 3,
  an octave higher)"), the shape a scale off the path starts in; a note
  written on a white key's neighbor with where it is played ("E♯
  (played as F)"), as is every such note the step names; as the
  person's own once it has passed, the same shape only when no note
  moves string ("Same shape as your A natural minor (position 1),
  passed Nov 20, with F♯ in place of each F.", "Built on your A natural
  minor (position 1), …; the middle B♭ is on the D string, fret 8, not
  the G string's fret 3."); for a major or natural minor position, the
  pentatonic box it is built on, the person's own once passed, and the
  two notes it adds, which the neck draws as squares ("Built on A minor
  pentatonic's box 1, with B and F added: the squares."), 12 frets
  higher where the position left the nut; a shape passed before,
  named the same way, with where it sits from there and where home moved
  in it ("Same shape as your A minor pentatonic (box 2), passed Nov 20,
  5 frets lower, at frets 2 to 5; home is now G (orange), not A.", on
  the same frets with another home, or at the nut, said for someone who
  may not know the word: "moved down to the nut (the strip at the end
  of the neck), which does your first finger's job"), the first passed of
  any that match and never itself, while a shape not yet passed is
  only "the major's", never "your"; the first note and the finger that
  plays it, and where the first finger rests when it isn't that one, as
  the fret under it may be one the scale doesn't play there ("Start on
  G, fret 3 on the low E string, with your second finger; your first
  finger rests over fret 2."), after how the hand sits and presses ("Thumb behind the neck.
  One finger per fret where the shape allows, fingertips just behind the
  fret, pressing only hard enough to ring, fingers hovering close."),
  then, string by string from the low E, where the hand moves up or
  back, steps back a fret for one string only, or stretches across five
  frets, with the frets and fingers there, so the words match the neck's
  numbers ("Move your hand back a fret for the G string: frets 4, 5 and
  7 with fingers 1, 2 and 4; then back up for the B string.", "Stretch
  across five frets on the A string: frets 5, 7 and 9 with fingers 1, 2
  and 4."); in
  the open position, which finger
  plays each fret ("your second finger plays fret 2 and your third finger
  plays fret 3"), and where it is box 1's shape at the nut (E minor
  pentatonic's) with no passed shape to name, that the nut does the
  first finger's job; how to pick
  ("Alternate your pick: down, up, down, up."); then how to practice it: to the
  click, as the part being played asks (one note per click at 80 BPM,
  slower at first and 5 BPM faster after 5 clean in a row, "right comes
  before fast"; then two per click at 60, which it says is faster, 120
  notes a minute; then eyes closed, at whatever tempo keeps every note
  even), never the rule, which the gate says once;
  for a mode the shape's whole line (one per click at 80, then two at
  60, starting at 60 if need be); every note even, the same length and loudness, in
  time with the click; for a
  mode, the note to listen for over the drone ("listen for F: it is the
  note that makes G Mixolydian sound like itself"); and the routine ("Play
  it once or twice, rest 10 to 20 seconds, repeat."), eyes closed left
  to its part. **Hear what makes it
  Mixolydian** (*Hear it* for a scale that isn't a mode) has three
  sounds, one at a time: the scale up and down over a drone at the
  click's tempo, a mode after its home's major or minor (*Hear G Major,
  Then G Mixolydian*) so the changed note stands out; a mode's backing
  chords (*Backing chords: G – F/G*), strummed over a bass on home, a
  slash chord explained under its checkbox ("F/G, an F chord over G in
  the bass."), the advice saying *Play*, as a *loop* is the player's;
  and *A steady G (a drone)*, alone or under the chords, the two as
  checkboxes above the button, the same checkboxes as Theory's. A mode's step puts this
  before *How to play it*, as its gate tests the ear; a scale's step puts
  it after. The gate's heading is short, "To pass this scale" or "To pass
  this mode", and under it the rule, said there once in the step: "Play
  each part 5 times clean in a row, at its tempo or faster, counting each
  run with Clean or Miss. A miss starts the row again; a slower run or a
  rest leaves it where it is.", a mode's adding "and get 9 of 10 right in
  the ear check", each row saying its tempo "per click". A sound with its own click takes the bar's and gives it back
  when stopped, or when its screen closes; starting the bar's
  click stops it and leaves the drone. A mode's **gate** is that shape
  in one part (the three runs above), then its **sound** (a minute over
  the chords and drone: "lean on F over the G chord; end each phrase on
  G", the ending Hear It gives) and its **ear**: the app plays the mode or its home's major or
  minor over a drone, ten rounds, each drawn on its own, and the person
  says which; 9 right passes, which guessing meets about once in a
  hundred checks (4 of 5 passed a guesser one time in five), and since
  no round follows from the ones before, the count right so far helps
  no guess. Each answer is said, right or not, with what the round
  played ("Round 3: right, that was G Mixolydian.", "Round 3: not
  quite, that was G major."), numbered so it isn't read as the round
  asked, and VoiceOver hears it, so each round teaches the ear; a round
  missed has *Hear That Again* beside it, to hear it knowing what it
  was. The last answer says the result aloud, and VoiceOver moves to
  the button that starts the next check. A check missed names the note
  to listen for and what next, with the buttons that do it in that
  order ("Ear: 7 of 10 right; it needs 9. Listen for F♯ in G major, F
  in G Mixolydian: hear the two again, then try again." over *Hear G
  Major, Then G Mixolydian* and *Try Again*); a second miss in a row
  says to come back tomorrow instead, as an ear often hears it after a
  night's sleep. Passed, its row says so ("Ear: passed. You told G
  major from G Mixolydian.") and its button is *Check Again*, never
  looking as if not yet started; a check missed after that keeps the
  pass ("Ear: 7 of 10 right this time; it stays passed."). The two answers are keyed 1 and 2, as the Daily
  Quiz's choices are, each key shown beside its button and in the
  Answer menu, for a hand on the guitar. **The coach passes the gate:** each run is
  counted with Clean or Miss, and 5 clean in a row pass the part being
  played, at its tempo or faster to the click (one note per click at 80,
  two at 60, a mode's shape at 60 or faster, one note per click or two,
  its how-to aiming for 80; the eyes-closed run and the sound at any
  tempo), the how-to giving only how to practice it ("Start slower if
  you need to: under 80 BPM, count 5 clean in a row yourself, then go 5
  BPM faster."); a miss starts the count again, and a clean run slower than the
  part's tempo (or with the click off) keeps it where it is, so the
  how-to's "start slower if you need to" costs nothing, and the step
  says so ("Clean at 70 BPM: under 80, so it doesn't count. Your 3 in a
  row stand."). The next part starts from nothing. Each part shows its
  count by what is left ("3 clean in a row, 2 to go"; "5 clean in a row
  to go" at none yet), since "3 of 5 clean" reads as three good runs out
  of five; VoiceOver reads the same. A passed part says the day it
  passed ("Passed today", "Passed Dec 1"). As Clean or Miss is marked
  on the gate, VoiceOver hears the gate's count, as the page shows it,
  never the session coach's, which counts a slower run the gate holds:
  "Clean: 3 clean in a row, 2 to go.", "Miss: 5 clean in a row to go.",
  why a slower run held it, as the step says it, or "Clean. Passed: 5
  clean in a row." with the part now played ("Now: Up and down, two
  notes per click at 60 BPM.") or the scale passed.
  The click moves to the part's tempo. *I Know This One* marks the whole
  scale passed for a player who can play it already, and *Undo* (or
  Edit › Undo) puts it back as it was, while the step shows (its help
  says "Undo takes it back until you leave this step."), and Edit › Redo
  marks it known again; an Undo that couldn't be saved says so ("That
  could not be undone. Try again.") until one is, and offers no Redo. Under
  the gate, *Your scale
  path: scale 2 of 16* shows where a scale on the path sits: the one
  before it, it, and the three after, each with its frets ("A minor
  pentatonic, box 1, frets 5 to 8") and passed (on its day), *Learning
  now*, *Next* or not yet, marked by a check, an arrow or a plain circle
  rather than anything that looks like a radio button, since the rows
  are read, not chosen; and under it, "You'll play each passed scale
  from memory, then again in the weekly review." **From memory:** a passed scale
  comes back on the 1st, 3rd, 7th and 21st day after it passes (*The
  method*), the last a check three weeks on before it joins the weekly
  turn, where it may not come back for weeks more:
  the scale step opens with it, *From memory: A minor pentatonic,
  box 1*, with no neck, sound or how-to to lean on, played once up
  and down at one note per click with the click at 80 BPM and judged with
  Clean or Miss (Return or Delete), which the step defines: "Clean: up
  and down without stopping, in the shape; one slipped note still
  counts. Miss: you stopped, lost the shape, or had to think where to go
  next." A miss only brings it back sooner, it says; after a miss, that
  one more puts it back on the path to learn again, and so does the
  review's minute. These count no rep of the step's own scale (the coach
  says so, in place of its count, and leaves Clean to the step's own
  words). Then the step's own work shows, under how it went: "Clean from
  memory: A minor pentatonic (box 1) stays passed"; a miss, the day
  it is played from memory again, and that one more puts it back; a
  second miss in a row, that it comes
  back for a refresher, the part below to pass 5 clean in a row again,
  and the step goes to that part, as the path brings a slipped scale
  before any new one. After its check days a scale joins the weekly turn: once a week,
  on the warm-up's loosening day (the same day of the week every week,
  which the step names: "Each Wednesday"), the step is instead a minute's
  review of the passed scale played longest ago, on the path or chosen
  off it, so passed scales come back one at a time. The review is a
  minute counted in by the click at 80 BPM (*Start the Minute*, the
  metronome's count-in), read as a clock from "1:00" like the chord
  drill's, with its *Stop the Minute* and *Restart the Minute*, and held
  while the session is paused; its first run
  is from memory, judged Clean or Miss before the neck shows (until then
  the step is headed *From memory: …*, without the lines about the
  scale's notes, which would give the run away), and the
  rest of the minute is played relaxed (up and down, then short phrases
  of the person's own, each ending on home, over the drone), with no
  runs to mark, though the minute counts toward the day: the coach
  says what the minute is for, and so ("Free play: short phrases of
  your own, each ending on home, over the drone. No runs to mark. When
  the minute is up, go on with Next Step (⌘→)."; on the session's last
  step, "… finish with Finish and Save.", as Next Step is dimmed
  there), with no dots and no Clean or Miss, the bar shows no count,
  and Return takes no run. Its help is *Feeling Tense* alone, from
  the run from memory on: *I'm Stuck*'s advice is for fixing a run and
  trying again, and free play has no run to fix, while the run from
  memory is one run, judged on its own, which "Hear it first" would
  give away; a Stuck card already open doesn't follow into either. *How to play it* is folded away in a review, so the first time's
  instructions don't read as the review's. Passing a scale says when it
  comes back, in plain words, naming it ("You'll play A minor
  pentatonic (box 1) from memory in 1, 3, 7 and 21 days, then in the
  Wednesday review, in turn with your other passed scales."), then the
  path's next ("Next time: …", or for the path's
  last, that it was); a scale chosen off the path names the path's next
  instead. With every scale on the path passed, the step says so and
  offers *Review Now* on the one played longest ago, or any scale through
  *Choose Scale…*. The step has its own *Choose Scale…* beside the
  scale's name (not while a scale is played from memory first), the
  same sheet as Today's; from the Session menu on another screen, it
  brings the session's screen back and opens there: the step works on the scale chosen from its
  start, and the session's step and its report name that scale; chosen
  after runs of another, they name both ("F major, position 3, then D
  Dorian, position 1") and credit neither with the runs. A
  teacher can send a different order. The path
  is not tied to the song's key; beside it, once the song's key is
  confirmed, Today and Choose Scale offer the song's own scale as the
  song's Key plays it ("The Song's Scale (G Mixolydian)", in the path's
  shape when the path has that scale, else its lowest shape the person
  knows: one whose home major or minor (a mode's), or the scale itself,
  plays a shape they passed string for string, on any home, as the
  how-to names it, so D Mixolydian after C major's position 1 starts in
  position 1; else its lowest shape: the open
  position, one finger a fret, as a song's scale is often played there,
  or the numbered shape that plays the open position's notes; the Modes
  page's Practice button chooses the same way), and its
  step says
  "The scale of Harbor Road's key." A scale step of another scale names
  the song's and where to find it; with no song or no confirmed key, it
  says nothing of one. Where the song's scale is a mode with the modes
  advice still open, Today's offer carries the advice and what fits
  meanwhile, every note of it in the mode: "Modes are best after: … Until
  then, G major pentatonic fits Harbor Road.", with that one click away
  too, on Today and in Choose Scale ("The Song's Pentatonic (G major
  pentatonic)"), whose step says "G major pentatonic fits Harbor Road,
  which is in G Mixolydian." A scale chosen on Today runs through the
  same gate, and once passed is a minute's review, counted in as the
  chord changes' minute is ("1 of 4").
- **Chord changes,** in two tabs, with its own *Choose Changes…* beside
  the step's title (and in the Session menu, from any screen): the same
  sheet as Today's, so a step planned on G to D can drill A to D, or the
  song's changes, instead; the step and its report name the changes
  chosen, as the scale step's do. *1. Choose shapes:* the song's key first,
  "Key: G Mixolydian (probably)", with *Confirm Key* and *Change Key…* (home
  note; major, minor, Mixolydian or Dorian). The guess weighs the song's
  chords (typed, or else found) against the key heard in its sound; a key
  chosen is kept beside the song, backed up, and never replaced by analysis.
  Under the song's chords, its own chords outside the key are named
  ("C and E7 aren't in D major. Songs do this often: play them as
  written.", or "now and then" when one is outside every mode the key
  borrows from), then each gets a line saying what it does and what to play
  while it sounds, as a musician names it; past three, the rest fold
  behind *Show N More*. The numeral counts from the major scale on the
  home note in every mode (C is ♭VII in D major and D minor alike), from
  the root's degree: ♭2, ♭3, ♭6 and ♭7 for borrowed chords, ♭5 for a major,
  power or dominant seventh chord on the tritone, as the blues writes them
  (B♭ and B♭7, never A♯, in E), ♯4 for a minor one, which leads up to the
  5th, and a diminished chord's raised. Where that would bring a double
  sharp or flat, or but for a minor chord C♭ or F♭, the other is used: G
  (♯IV), not A𝄫, in D♭; F♯7, not G♭7, in C; Cm, not B♯m, in F♯; Ddim
  (♭vii°), not C𝄪dim, in E. The chord is named as it sounds where its letter would read C♭ or F♭
  ("B (♭VI)" in E♭), and its notes keep their letters with where each
  is played after ("C♭ (played as B)"). The first rule that fits names it:
  - **V of …:** a dominant seventh, or a major chord on home or that
    no everyday mode holds, a fifth above the next chord, which isn't home
    or diminished, and which the key or a parallel mode holds or which
    leads on itself, as dominants chain (E7 A7 D7 G7 in C). It keeps the
    key's letter where the key has its root (G♭7 into B in D♭), else is
    written a fifth above that chord as shown: "F♯7 (V of vii) leads to
    Bm", and F♯7 into B in E♭. "E7 (V of V) leads to A".
  - **Passing:** a diminished chord a half step below or above the next,
    on whichever of the key's own letter, where the key has its root, the
    letter beside the chord it passes into, or that chord's own letter
    reads easiest, in that order among equals: Bdim into B♭ in D, D♯dim
    up into Em and Fdim down into it, F♯m7♭5 into F and Adim into A♭ in
    a minor key. "D♯dim (passing) steps up into Em".
  - **Borrowed:** the parallel major, minor, Mixolydian or Dorian holds
    it, or Lydian in a major key, Phrygian in a minor one, each a note
    away. It names a mode a note from the key's first, else the parallel
    major or minor, as a teacher would: C from D Mixolydian, F from D
    minor, in D major. "C (♭VII) is borrowed".
  - **Outside the key:** anything else. "E♭ (♭II) is outside the key".

  A minor key holds its major V and V7 and the diminished chord on its
  raised 7th. Each line then says which of the key's notes the chord
  changes, letter by letter, and by a fret when every change is one way:
  "While C plays, play the note C in place of C♯, a fret lower." A
  leading or passing chord's changed note says where it goes: "G♯ steps
  up to A." When every time the chord sounds falls in sections of one
  name the person kept, worked out from the found chords' times and never
  saved, the line names it: "The verse borrows C (♭VII)", by the
  sections and key as they are each time the step shows, so a section
  renamed or a key chosen in the song's step after it is said on coming
  back. It adds "so it
  sounds Mixolydian" only when that mode changes one note of the key's
  and has every chord played in the section, and never for a diminished
  chord, which colors a moment but sets no mode. Beside each line a button
  (ⓘ, "Why C major fits") shows why under the line, and hides it again:
  what the numeral counts ("♭VII is built on C, a fret below C♯, the 7th
  note of the D major scale") and where the chord comes from. Inline, as
  it was built when a popover failed the accessibility audit for having
  no description: SwiftUI leaves a popover's own window unnamed, and a
  label on what it held didn't name it. A popover whose window is named
  passes, as the person menu's, Add Chords…'s and the song status's do.
  A reason closes when its line goes, as a new key takes the chord in.
  Only chords the person kept are named; per-section keys, for a song
  that really changes its home note, are #315.

  With no chords typed, the loop the found chords repeat most is offered
  (*Use These Chords*), and any chord in it outside the key is marked to
  check by ear: "F isn't in G major. Songs often use chords outside their
  key, but finding chords can go wrong: hear the change, then listen for
  it in the song", with *Hear C to F* to strum the change into it. Then each chord
  of the song with its ways to play it (full barre, smaller shape, easier
  voicing, capo with open shapes; for G, its 3-2-4 fingering beside the
  2-1-3, as the ring and middle fingers keep their shape into C), each
  titled apart from the rest (a power chord by its root's string, "Power
  chord, root on the low E", named in its note, "B5: root …", as "B5" in
  a title reads as a fret; a shape behind the capo by its shape, "E
  shape", its note saying what it sounds as, "Sounds as G."; G's open
  chords by their fingers, "Open chord, fingers 2-1-3"), the lower of two barres first (Bm's at fret 2 before
  fret 7, though a chord whose easiest way is a barre keeps the E shape
  first, as it plays until a shape is chosen), a diagram with its strings
  named under it as every neck names them (E A D G B e), frets, a note
  and a difficulty; the choice is the person's own, saved with their
  setup of the song (others who practice here choose their own), and
  plays when picked.
  A line above the boxes says how to read them: the numbers are fingers,
  × an unplayed string, ○ an open one, and the frets under each box run
  from the low E, each string's fret written one way ("x-3-2-0-1-0",
  "x-x-10-9-8-8"); the chosen box has a checkmark in the label color
  as well as its accent border, so the choice holds whatever accent the
  person chose. Behind a capo the capo bar takes the nut's place,
  opaque as a capo is, "Capo N" on it, ending a point above the first
  row's dots; its gray measures only 1.37:1 against the window in light
  and 1.77:1 in dark, so its label says what it is. A chord typed that PracticeKit doesn't know is said under the
  field it was typed in. One capo serves the whole song: until a way is
  chosen, the capo set on the person's guitar in the player's Tuning and
  Capo (standard tuning) fills it in, for this visit. It says what it does
  to the chords shown: "With a capo at fret 3, you play E and A shapes;
  they sound as G and C." With none chosen, it says a capo becomes the
  nut: clipped just behind a fret, the tuning checked, open shapes
  played above it. *2. Practice changes:* the song's
  changes ranked by need (frequency and the person's slowest), each showing
  the chosen shapes, and a **one-minute changes** drill (timer, read as
  a clock from "1:00", which VoiceOver says as "60 seconds left"; count;
  last and best; *Hear the change*). Until the minute is up it says what a
  change is and its pace, which the click doesn't set: "Strum once on
  each chord: G to C is one, back to G is two. Not in time: as fast as it
  stays clean. The click only counts you in.", how to move: "Lift and
  land your fingers together, as one shape, and look where they go
  before you move.", any finger the two shapes press alike ("Keep your
  first and middle fingers down: C and Am both press them where they
  are."), and what makes one clean:
  "Clean: every string of the new chord rings (those marked × stay
  silent)." The minute is counted in with the click's
  own count-in (its bars, at least one, at its tempo, beats shown as
  they click with the bar's, "1 of 4", which can't be read as a
  countdown), so the first change isn't lost; a click already running
  starts its bar over to count it in, and plays on after it. Start or
  stop the click during the count-in, or change its tempo, and the
  count-in plays on as it began: the change follows it. While it runs, *Stop the Minute* ends it without a
  count and *Restart the Minute* starts it over, counted in, once past
  its count-in, as nothing has been played yet before then. When it is
  up, "Time's up. How many clean changes?" asks for the count, with the
  change's last and best beside it to measure it against ("Last 18, best
  21."), and once saved, "Saved: 21 clean changes.", the change's row
  above showing its last and best. *Start the Minute* is the step's one
  large button (not a prominent one, which reads as the default: Return
  is Clean), and *Hear the Change* sits
  under the change's two boxes. The count is stepped with − and +, or
  typed: it is drawn as a
  field, which opens when clicked or when a digit is pressed (typed in
  it, and the next after it), as the tempo does, and takes the keyboard
  only then, so Space and Return keep working until then; − or + while
  it is open closes it on the count they set. The minute
  holds while the session is paused. A pause during the count-in ends
  it, back to *Start the Minute*: nothing has been played yet, and after
  the pause the person starts the minute once their hands are back on
  the guitar. Two chords chosen on Today are drilled the same way, kept
  under no song, and chart with every other change in Progress. A song saved with
  its Key moved is drilled as it is heard: its chords, its key and the
  chords found are moved with it ("Key: A major (probably), with the song
  moved up 2 frets"), since those are the shapes the hands play along to;
  what is typed or chosen is kept as the recording has it, so the Key can
  move again without changing the song's chords. Each change's minutes are
  kept under the chords played.
- **The journal and reports** name what each step worked on ("Scale, F
  major, position 3") and say when a session was stopped early or cut
  short. The journal says how each step went; a step with no run marked
  says no more than its time shows. Minutes come only from its paced
  time, the pauses left out. A step not paced (passed through in under 5
  seconds, cut short by a Stop, a Quit, its window closing or its
  person removed, or in a session the app crashed or was forced to quit
  in, ended at the next
  launch) has only its span from first start to last leaving, which
  holds its pauses (a closed lid too) and any steps played between its
  visits: enough to say it took little, never how many minutes it took.
  The step such a session was on has no time known: the session ends at
  the last thing it kept. Little is under a minute, or under half the
  step's planned time where that is less, so a one-minute Hear it first
  heard for 45 seconds was heard. Where it takes runs: "not played" if
  it took little, as Session Saved says of a cold run (skipped, as for a
  song that couldn't play); "4 min, no runs marked" if paced longer, as
  a warm-up or a scale is often played without a mark; else "no runs
  marked". Hear it first or a break that took little says "skipped",
  else "done"; Tune says "done".

### Songs

- **The songs listed** are every song folder in the library. A folder that
  can't be opened (its permissions changed, say) is left out, and a banner
  names it, says its songs and practice are kept, and offers *Show in
  Finder* (every such folder) and *Try Again*, which reads every window's
  list again; the rest are listed. A reviewer's reply is taken in all
  the same: it names its songs by the folders' names, which the
  library's list of songs holds without a folder being opened.
- **Songs PracticeKit has no details for**, folders in the library the
  practice history doesn't know (after it started afresh, or a song from
  another Mac or a Debug build), aren't listed: a notice above the
  player bar says what comes back and what doesn't, "Three songs in your
  library aren't listed: PracticeKit no longer has their details. Add
  Again lists them with their tracks. Their names come back only from
  mixes you exported. Their sections, chords, lyrics, key, tempo, tuning
  and capo need setting up again, and so does each person's setup: mix,
  speed, the Key you set, the click, Match Your Tuner, chord shapes, rigs
  and tab part.", once a read
  opened every song folder, with *Add
  Again* and *Dismiss*, which puts it away until another such song is
  found
  (its help: "Dismiss. File › Add Songs Again still lists them.").
  File › *Add Songs Again* does the same, shown only while there are
  such songs, as Finder shows *Put Back* only for what is in the Trash.
  *Add Again* lists each song from what its folder holds: its newest
  whole separated tracks, their length, the tempo and tuning heard in
  them again, at the gain their own tags keep, so it plays as loud as
  before; its name from its newest mix whose name can be read, by its
  tags where export tagged it, else by its file's name, so a song
  renamed since its last tagged export comes back under its new name,
  but as its newest tagged mix holds it where the file's name is that
  title made safe for a file ("AC/DC: Thunderstruck", never
  "AC-DC- Thunderstruck"), and its artist and album from its newest
  tagged mix, whatever its
  title, as the folder holds only that song's mixes (less what export
  added, in both); else "A song without a name" and its length, "A song without a name (4:12)",
  so rows can be told apart; and its tab, when exactly one is beside
  it. Its sections, chords, lyrics and practice were the history's, so
  it starts without them; its help says so. Tracks an earlier
  PracticeKit made keep no gain in their tags, as it was kept in the
  history alone, and tracks already scaled can't give it back: for
  those songs alone the notice adds "It may play a little quieter, as
  an earlier PracticeKit made its tracks." (of several, "Two of them
  may play a little quieter, as an earlier PracticeKit made their
  tracks."), "may" as tracks that needed no lowering lost nothing, and
  a count that begins a sentence spelled out. What brings them back is
  in *Add Again*'s help, not the notice: importing the song's file
  again, which brings a song still without a name in as a new song,
  as an import finds a song by its title.
  While it adds, the notice counts the songs, "Adding 2 of 3 songs
  again…", with a bar and *Stop*, which offers the songs left again, as
  each song's tracks are read whole and a large library takes minutes;
  each song is listed in every window as it's added, and closing the
  window gives the rest up. A song whose tracks can't be read
  stays, said with what to do ("Couldn't add a song again, as its
  separated tracks couldn't be read. Check that you can open its folder
  in Finder, then click Add Again."), with *Show in Finder*, which only
  then shows, as their folders are named by number. A folder with no
  whole tracks is
  never listed. VoiceOver says the notice as it appears and as it
  changes, once for all the windows. It is blue, with an arrow turning
  back, as an offer, never the problems' yellow, and a line parts it from
  the banner of problems when both show.
- **The window reads the songs after it opens**, away from the main
  thread, and shows no screen until that first read ends: not read yet
  isn't no songs, so a screen never offers to import some, or plans the
  day without them, before then. A first read that takes over a second,
  as a slow or sleeping drive's does, says so in the screen's place
  ("Reading your library…", under a spinner), with how many songs added
  wait their turn to import, a song importing not counted ("2 songs wait
  to import. Choose Import in the sidebar to see them."), where the
  window was blank. Import isn't behind it: the import queue doesn't
  wait for the read, so the Import screen shows when chosen, as a song
  added at launch chooses it, its Stop in reach. After ten seconds it
  says where the library is, a drive by name ("Your library is on
  “Backup Drive”. If that drive is asleep or disconnected, connect it,
  or choose another library."; on the Mac's own disk, "This is taking a
  while. You can keep waiting, or choose another library."), and offers
  *Choose Another Library…*, as a drive that never answers would leave
  the person waiting with nothing to do. It opens the folder chooser
  Settings › Storage's *Choose…* opens ("Choose the folder that holds
  your PracticeKit library.", its button *Choose Library*), and a
  chooser that fails to give a folder says so in the banner. The drive
  is named from the library's path, never asked, as it may be what
  won't answer. The ten seconds count from when the window began
  reading, so a visit to Import and back neither starts them again nor
  says them twice.
  VoiceOver hears each as it shows. A read again keeps the songs listed
  meanwhile. A first read that fails lists none, and the banner says why
  with *Try Again*.
- **No song chosen** says *Choose a Song*, with *Continue Harbor Road*,
  the song the person spent time with last that can play (in a session
  or played outside one, from the journal), as its default button, and
  *Go to Today* beside it to plan a session; with nothing practiced yet,
  *Go to Today* alone, the default. While a session is on neither is the
  default, as Return marks a run clean. With no songs at all, *No Songs
  Yet*: "Drag songs into this window, or click Import Songs.", with
  *Import Songs…*.
- **What still fails when tried again** begins "Still couldn't", so the
  click is seen to have tried. Work done as the library opens (the
  session left open when PracticeKit last quit) is said once, and no
  more once it works.
  Saves that failed are named together, as *Try Again* makes them all,
  and each song once with what of it wasn't saved ("Couldn't save Song
  A's key name and speed and your goal."); several takes of a song are
  counted ("2 of your takes recorded along with Song A", and "Alex's
  take recorded along with Song A" once someone else practices), so a
  second never reads as the first. A save of the player's
  settings names only what changed since the last one kept ("speed",
  "mix and key setting"), in lowercase words mid-sentence, so moving
  *Slower* alone never reads as the whole mix; the key the song is in is
  its "key name", never read as the Key control's "key setting". Each
  such save writes the person's whole setup of the song, so a later
  one, saved or failed, stands in for an earlier failure; saves of a
  journal record's different values (how a session felt, how its song
  felt) each keep their own, so *Try Again* redoes both. While the
  person's setup of a song can't be read, the song plays as it is, and
  a change to it isn't saved over what couldn't be read, which would
  erase it: it is said at the first change ("Couldn't save your change
  to Song A's speed: what was saved before couldn't be read, and saving
  would have erased it. Click Try Again to read it again and save your
  change."), and kept, even once the song is left. *Try Again* reads the
  setup again and keeps the change over it: what the person changed is
  theirs, the rest as it was saved. Such a change is held as its
  window's: a save in another window, which writes that window's own
  setup, never stands in for it, nor does another window's change held
  alike, so each is saved, by *Try Again*, Quit, or the song's setup
  read again in any window. A first change of a song never set
  up names only itself ("speed"), never the mix it didn't touch.
  A failed save says what to do for why it failed (#451), read from
  what the save threw: out of space, "Your Mac is out of space. Free up
  some space, then click Try Again.", with Open Storage Settings; a
  folder that can't be changed (locked, without permission, or on a
  read-only drive), to check it with File › Get Info in Finder; and,
  when why isn't known, both checks, free space and the library's
  drive. A take names its folder or its drive (above). Saves said
  together, and Quit's question, say what each asks when they ask
  alike, and both checks when they don't.
  However many windows show the notice, VoiceOver says each problem once.
  *Try Again* redoes work for the person it was done for, even after
  the window has moved on to someone else, whose screen it then leaves
  as it is, never switching it back: one person's goals, cards,
  lessons, month, songs' groups, setlists, quizzes, progress or stuck
  song never show, or save, under another's name.
- **Quit saves first, then asks**, the app running on meanwhile. It
  saves what waits to be saved (a fader moved within the last half
  second) and waits for takes still being saved, ten seconds at most.
  Then, once the library's drive answers (a drive that hangs would hang
  the app with it, so it is asked first, five seconds at most, away
  from the app's main work), it tries each save that failed again
  (anyone's, waiting for *Try Again*, or dismissed: the banner's
  *Dismiss* puts a failed save away, never forgets it), and quits if
  they all save. If one doesn't, an alert, "Some changes couldn't be
  saved", names what, as the banner names it, and what quitting does
  ("Still couldn't save Song A's key name and speed. If you quit now,
  Song A opens next time as it was before these changes."; "the change
  is lost" or "these changes are lost" for what isn't a song's), with
  *Try Again* (Return), which tries again and asks again if one still
  fails, *Quit Anyway* and *Cancel*. A change to a song's setup made
  while what was saved couldn't be read is asked about the same way
  ("Still couldn't save your change to Song A's speed: what was saved
  before couldn't be read… If you quit now, Song A opens next time as
  it was before this change. Click Try Again to read it again and save
  your change."), its *Try Again* reading the setup again. A
  take still being saved past the wait is asked about under "A take is
  still being saved" ("If you quit now, it's lost.") with *Wait*
  (Return), which waits again and asks again, *Quit Anyway*, and
  *Cancel* (Escape), which goes back to the app, the take saving on;
  several are counted ("2 takes are still being saved", "they're
  lost"), and one quitting ended, beyond those the person accepted
  losing, is "Another take is still being saved". A
  review window's reply is kept as it is written, so Quit asks only
  about what this Mac couldn't keep, under "Your reply isn't kept on
  this Mac", with *Try Again*: one sent ("…If you quit now, comments
  you send Sam next may show up twice for Sam."), and one as written
  ("This Mac couldn't keep your reply to Sam's report as you wrote it.
  If you quit now, what you wrote since it was last kept is lost."),
  a window closed meanwhile among them. Songs importing, or waiting their
  turn, are asked about there too, the count in the title and the
  names in the text ("2 songs are still importing": "If you quit now,
  Song One and Song Two stop, and you'll need to import them again.";
  three named, then "and 2 more"), alone with *Keep Importing* (Return,
  and Escape) and *Quit Anyway*. Songs waiting for an instrument
  separator that isn't coming (its download put off, paused or failed)
  aren't importing: "1 song is waiting to import", "Song Three is
  waiting for the instrument separator. If you quit now, you'll need to
  import it again.", with *Cancel*. A window's songs end as it closes,
  so none of a window closed is asked about. Quit is the Mac's own:
  ⌘Q and the app menu's Quit, with *Quit and Keep Windows* (⌥⌘Q) its
  Option alternate, the Dock's Quit, and logging out or restarting all
  ask the same, and with nothing to ask about they quit at once. A
  sheet with an export or a copy of its mixes still working, running
  or stopping, blocks Quit, as any sheet does on a Mac: ⌘Q, the Dock's
  Quit and a logout beep, unasked, and the work goes on, so a logout
  stops there. Every other window's export sheet blocks it meanwhile
  too, so what another window's export came to is still there after.
  Once it has stopped, or on the export's choices or what
  an export came to, Quit closes the sheet and quits, losing nothing,
  as the mixes are on disk; Quit closes it before it asks anything, so
  a question answered to stay (*Keep Importing*, *Cancel*) brings the
  sheet back as it was, what the export came to and *Export Again*
  kept. Log Out and Restart are tried only as
  their quit event, sent by the app to itself under UI test, never for
  real; before a release, the maintainer checks by hand a real Log Out
  and Restart with nothing running and with an export running. The
  separator's download goes on from where it was at the next launch,
  and isn't asked about.
  Each loss after the first is said in full with what it is, as the
  title names only the first. The alert
  ends "Everything else is saved." only when Quit knows it: not when
  the drive didn't answer. When another app is in front, as it can be
  for the Dock's Quit or a logout, the alert gets no keys until the
  person brings PracticeKit forward: a click answers it there, and
  Escape does once PracticeKit is in front. Escape always chooses what
  stays, whatever it is called. Only then does Quit end what quitting
  ends (a take
  being recorded, the session, a quiz left part-way), so *Cancel*
  leaves them as they were; one of those that fails to save is asked
  about the same way, but without *Cancel*, as staying wouldn't put
  them back. A read that failed asks nothing, as the next launch reads
  again, nor does a change refused and not made, work begun again by
  *Try Again*, or what opening the library puts right (a session left
  open ending), which the next opening puts right again. The banner
  names the latest failure, by when
  it first failed: what *Try Again* makes again and still can't keeps
  its place, and so does a read it said again ("Still…") that fails
  once more as the window reads afresh after *Try Again* saved
  something (the person's journal); a read it only begins (a song's
  takes) that fails is said as new. What the library puts right as it
  opens it names only when nothing else is said. *Try Again* makes the
  person's saves first, so a read it makes again reads what they wrote.
- **Waveform** (#31): the mix, or with *Show Each Instrument* (⇧⌘L) a
  lane for what you hear (following mute and solo) above a lane per stem,
  a stem not heard drawn faint. Under it, beside zoom, checkboxes show
  each instrument, the chords, tab, notes and lyrics, as the View menu
  does, so a beginner finds them on the player; they wrap where the
  player is narrow. Zoom ⌘+ / ⌘− up to 16x, ⌘0 for the whole song;
  zoomed, the window follows the play position, with a ruler of times
  above it (a tick every few seconds, as many as fit). Clicks and drags seek
  and loop in every lane.
- **Chords** (#1): *Show Chords* (⌃⌘C) puts the chords in time above the
  waveform, scrolling with the song, with the chord now and the next one
  counted down in beats ("Now: G  Next: D in 3 beats"), so a change is
  ready before it comes. *Find Chords* drafts them from the
  guitar and bass (spectral-peak chroma on each beat, the bass's note for the
  root, the key favoring its own chords, a Viterbi pass so they don't
  flicker); the person corrects it: add one at the play position as it
  changes (*Add Chord Here…*, ⌃⌘K), and rename or remove a chord from its
  menu (*Rename G…*, *Remove G*), from the same buttons beside the lane for
  the chord at the play position while paused (playing, they'd act on
  whichever chord had come by), or as VoiceOver actions; Edit › *Undo
  Remove Chord* puts one back. The naming sheet says how to type one ("the
  letter, then the kind: G, Am, D7…; # or b for a sharp or flat"), with no
  placeholder that reads as the answer, and behind a capo or on a guitar
  tuned down, to type the shape played ("Shapes for capo 2: type the
  shape you play. A G shape here sounds as A."). There, a chord says both
  names, the shape and what it sounds as: "G (sounds A)". When a move of
  the capo makes the song's chords easier than the person's does, the
  lane offers it in Tuning and Capo's words: "Easiest with capo 3: G
  shapes." where the move is the easiest capo, "Easier with capo 2: G
  shapes." where it isn't, and where the person's capo is the band's,
  what the move leaves ("Easier with capo 2: G shapes. The record's part
  is played at capo 7."), with *Use Capo 3* (*Take Capo Off* for none).
  Kept for everyone
  in the journal. Finding over a person's chords asks first, naming
  them as they came: *Find Chords Again…*, "Replace your corrected
  chords?", for a draft found and corrected, and *Find Chords…*,
  "Replace the chords you added?", for chords typed in by hand and never
  found; the ellipsis only then. It says that, while the song is open,
  *Edit › Undo* brings them back (Undo closes with the player, and a
  replacing draft found after that is let go):
  *Undo Find Chords*, after any find, puts back the chords it replaced,
  as they came (found, corrected or added), and *Redo* the draft. The
  journal decides, as another window may have changed them since; a
  change made there since stays, and ends Undo and Redo here. While a
  draft is found, "Finding chords…" and a spinner stand in Find Chords'
  place, and where there were none, the lane says "No chords yet: a
  first draft is being found from the sound.", not asking for a chord,
  as one added then would make the draft be refused. Chords all
  taken out, by Remove or by Undo, read as none: the lane says "No
  chords yet…" again, with no easier capo, and Find Chords asks
  nothing. A draft refused for chords changed while it was found says
  who changed them: this window, by a correction or by Undo or Redo of
  Find Chords ("You changed the chords while they were being found, so
  the draft didn't replace them."), or another ("These chords were
  changed in another window, so the draft found didn't replace
  them."), each ending "Find the chords again to replace them."
- **Tab** (#36): *Show Tab* (⌃⌘T) shows a tab imported from Guitar Pro 7/8
  (`.gp`) or MusicXML (`.musicxml`, `.mxl`), kept beside the song as it came
  under a name of its own, `tab-<its ID>.<ext>`; the journal keeps which
  tab is the song's and where it lies over it for everyone, and each
  person's setup of the song the part they chose, for that tab. With
  none, it says where one comes from:
  tab websites offer them to download, and Guitar Pro and MuseScore save
  them; an older .gp5 or .gpx opens in MuseScore (free) to export as
  MusicXML, which choosing one says too; and tabs found online are often
  wrong in places, so check them by ear. A tab whose file can't be read
  offers *Import Tab Again…*. *Import Tab…* and *Remove Tab* are in the
  File menu too, with *Import Lyrics File…* and *Remove Lyrics*. *Remove Tab* is in the tab's menu (and a VoiceOver action on its
  heading), never a trash can one stray click empties. It moves the
  tab's file to the Trash, and *Edit › Undo Remove Tab* puts it back
  (*Redo* removes it again), which the panel says meanwhile: "Edit ›
  Undo Remove Tab (⌘Z) brings it back."; with the Trash emptied since, *Undo*
  changes nothing and says so ("The tab's file is no longer in the
  Trash, so it can't come back."), and ends there, as a Mac's Undo that
  can't restore does. Where the
  Trash won't take the file (a drive without one), it stays in the
  song's folder renamed "Removed tab-…", which the tab panel says
  plainly, not as a problem, as the tab was removed as asked, with *Show
  in Finder*; *Add Again* never brings the tab back and *Undo* still
  does. Importing a
  tab ends that Undo, as does a tab changed in another window, which
  stays ("This song's tab was changed in another window, so it stays as
  it is."). Repeats and first and second endings are
  played out; quarter notes follow the song's beats from bar 1 (on the first
  beat, or wherever *Bar 1 Starts Here*, ⌃⌘B, puts it; *Bar length* Half or
  Double for beats at another pace, labeled so it doesn't read as a speed
  or as the looper's Half Time feel), so the tab keeps time as the band
  does. The song's chords, from its chord lane, are written over the
  bars, at each bar line and change, as recorded since a Key shift moves
  the song, not the tab. Whenever the frets as written won't sound with the
  song on the guitar as set (Key, the person's capo and tuning against the
  tab's), it says what to do: "Played as written, the tab sounds 2 frets
  lower than the song: put a capo on fret 2, or go back to the original
  key", with *Use Capo 2* (*Take Capo Off*) and *Original Key* (or the Key
  that fits). The capo it offers is never above fret 7, where a capo
  cramps the frets too much to help, or above the person's own capo
  where that is higher (a person at capo 9 isn't told to take it off):
  a tab whose fix would need one higher offers Key alone; and while a
  session's step holds Key, the note offers no capo, as Key's row and
  the chord lane don't. A tab for another tuning, "This tab is for Drop D and your
  guitar is in Standard: retune to play its frets as written", with
  *Tuning and Capo…*; where a bar
  picks out its chord (every note the
  chord's, on three strings or more, each string keeping one fret) it says
  "hold the chord", so a novice holds the shape rather than fretting note
  by note. Each bar's number sits above the staff at its bar line, as
  printed music numbers bars. *Loop Bars…* loops by bar number. Older Guitar Pro files are
  #201.
- **Notes** (#11): *Show Notes* (⌃⌘N) puts a piano roll under the waveform
  for Guitar & Other, Bass or Vocals, following playback (the waveform's
  window when zoomed, otherwise twelve seconds), with the notes sounding now
  named for the song's key, each once and without its octave ("Now: G B"):
  a guitarist plays a note wherever the hand is. Behind a capo of the
  person's own, or on a guitar tuned down, they're named as the chords
  are, by shape and sound ("G B (sounds A C♯)"). A note alone says where
  it's played lowest on the person's guitar, as tuned and with their capo,
  as a riff picked note by note wants it ("Now: G, the low E string, fret
  3"), and their help gives each note's octave and place ("G2: the low E
  string, fret 3", "B3: the open B string", "C♯4: the B string at the
  capo"), a fret behind a capo counted from it too ("fret 4 (2 above the
  capo)"); low and high name the outer strings alone (open G's second G
  is its "3rd string (G)"). Behind the notes, a faint line on each beat the
  click plays and a stronger one where it accents a bar, so a riff's rhythm
  reads against the pulse; every row is named where the names fit, else
  each C and the natural notes that fit between. Found from the stem by
  harmonic summation (D1 to E6), a guide to check by ear rather than a
  transcription.
- **Lyrics** (#10): *Show Lyrics* (⌥⌘L) puts them under the waveform, the
  line being sung bold on a tinted band and kept in view, the rest in
  the primary color; untimed lyrics read as plain text. Where the song
  has chords, each timed line is led by its own, as a chord sheet writes
  them and named by the shape the person plays: the one sounding as the
  line starts and each change before the next ("G C").
  They come from an imported `.lrc` (or text) file, or from LRCLIB when the
  person allows it, and are kept in the journal for everyone. Allowed,
  a song's lyrics are looked up on their own when it opens, quietly: a
  song LRCLIB lacks, or a lookup that fails, says nothing until the person
  asks with *Look Up Lyrics*. *Remove Lyrics* is in the lines' menu (and a
  VoiceOver action on the heading), never a trash can beside them, and
  leaves a mark (`lyricsRemovedAt`) so they aren't looked up again unasked.
  *Edit › Undo Remove Lyrics* keeps them again, mark cleared (*Redo*
  removes them again), which the panel says meanwhile: "Edit › Undo
  Remove Lyrics (⌘Z) brings them back."; lyrics kept since, by an import or a lookup here
  or in another window, end that Undo and stay ("This song's lyrics were
  changed in another window, so they stay as they are.").
- **Tuning and capo** (#35): a song carries the tuning it was recorded in
  (standard, E♭/D/C♯/B standard, Drop D/C♯/C, Open G/D/E/A/C, DADGAD;
  Drop C♯ spelled in flats as E♭ standard is, "Drop C♯ (D♭)") and the
  band's capo, which the journal keeps for everyone; standard until a
  person says otherwise. Both capos, the band's and the person's, go on
  frets 0 (none) to 12, one range shared with the journal's rule and
  Key's capo moves (`GuitarSetup.capoFrets`). *Shift the Song Up 2 Frets* shifts the song so the band's
  shapes fit the person's guitar with no capo or the band's (by −offset −
  band's capo + your capo), and says what it makes up for (the song's
  tuning, the band's capo). A capo of the person's own, at another fret,
  is for shapes of their own: the song stays in its key, no shift is
  offered, and the sheet says what to play ("Play G shapes with capo 2;
  the song stays in A"); *Retune* opens the tuner on the song's tuning,
  saying which strings move and how far ("To play along, tune your low E
  string down to D (2 frets lower)"). Drop and open tunings can only be
  retuned to. Once the person retunes, the
  chord lane names each chord by the shape they finger, E and not E♭ on a
  guitar tuned down for an E♭-standard song, and says so ("Shapes for E♭
  standard (half step down)"); a tab names its chords by the shapes its
  own tuning fingers. The easiest capo for the
  song's key is suggested with its shapes: the key Key shows, as chosen
  or as its chords and sound suggest (a mode as the major or minor of
  its home), so the advice never contradicts it; the sound's guess
  alone only until that key is read. The line names the capo, then its
  shapes, as the chord lane does: "Easiest with capo 3: G shapes.",
  "Easiest with no capo: G shapes." A move of the person's capo, on,
  off or along the neck, is offered by one rule: a move (any fret to 7,
  or none) only where its shapes rank as easy as the ones the person's
  capo gives or easier (G D C A E, then Em Am, the order where each
  key's barre chords fall; any open ones where theirs aren't) and it
  costs less (a capo 1 + its fret, none 0); of those, the cheapest.
  Shapes rank as easy only 12 frets apart, so a capo on 12 is offered
  *Take Capo Off*. Up to fret 7, a capo whose shapes rank easier than
  every cheaper move's stays: C♯ behind capo 6 (G shapes) keeps it, and
  C behind capo 10 (D shapes) is offered capo 5 (G). No advice offers a
  capo above fret 7, where it cramps the frets too much to help, and a
  capo above it always gets an offer: the move the rule allows, else the
  easiest capo (F behind capo 10, G shapes: capo 3, D shapes). No Key
  move for a run or capo it holds asks for one above fret 7 or the
  person's own capo, whichever is higher (a person at capo 9 isn't told
  to take it off). D minor isn't an open key (its Gm, B♭ and F are
  barres): a D minor song is offered capo 5 with Am shapes, E♭ minor
  capo 6. The line calls the move it offers "Easier" where it isn't the
  easiest capo: a song in A behind capo 7 (D shapes) reads "Easier with
  capo 2: G shapes." beside *Use Capo 2*, and in E behind capo 4,
  "Easier with capo 2: D shapes."; where it is the easiest, "Easiest
  with no capo: G shapes." Where the person's capo is left on as easy (a
  tie, or shapes easier than the song's own), it reads "Keep your capo
  on fret 2: G shapes." Where the person's capo is the band's (theirs on
  the band's fret, above none), the move is still offered, and the line
  says after it what the move leaves: "Easier with capo 2: G shapes. The
  record's part is played at capo 7." (a song in A recorded at capo 7
  with D shapes), only while Key is the record's: once Key is shifted
  the band's fret no longer plays along with the song, and Key's row
  offers its capo there, so the note never sits beside Key's offer. A
  guitar in an open tuning is offered no capo and no shapes named, as
  its shapes are its own. While a session's step holds Key, the sheet
  names no easiest capo, as Key's row and the chord lane don't. After a
  shift into a key whose easiest shapes need a capo, the Key row offers
  it too ("Or capo 1 and play E shapes", *Use Capo 1*), and after a
  shift onto a key whose own shapes are easier than the capo's, taking
  it off ("Or play G shapes with no capo", *Take Capo Off*): beside Key
  where the row fits, else under it, Key's value never cut. When it does, the tab's note
  names the capo without a second *Use Capo* button, and the chord lane
  leaves it to the Key row. *Tuning and Capo…* starts with the person's guitar
  (their capo), then the ways to play along, and hides how the song was
  recorded behind *Change* ("How the song was recorded: Standard
  tuning"), since
  a novice rarely knows, with "Not sure? Standard is right for most
  songs." under its choices: a button, not a disclosure triangle, whose
  action Apple's accessibility audit doesn't find in a grouped form.
  Escape closes it, as Done does. Export shifts by the tuning.
- **A song that can't play** ("Can't Play “Harbor Road”", named for the
  song) has no mixer: its toggle leaves the toolbar, and an open mixer
  closes, with nothing to mix; a session's mixer kept open shows again
  on the next step whose song plays. The player's own can't-play pages (tracks
  unreadable, speakers unreachable) name the song the same way.
- **Tempo** (#254): the song's tempo is its full speed (to the nearest
  BPM), which Progress, the Journal's block, reports and the coach
  measure runs against. Found on import, or else, for a song with no
  tempo at all, the first time it opens, from the beats found in its
  drums (kept as its found tempo where it gives 40–240 BPM, a song's
  beat), it reads "92 BPM, estimated" (in the player's controls) beside
  *Check Tempo…*; while the beats are being looked for, "Finding the
  tempo…", the button held back until they are; once confirmed,
  *Change Tempo…*; with no beats found either, "Not found" and *Set
  Tempo…*. Each opens *Song Tempo* (⌥⌘B). The speed
  goes from 25% to 125%, and reads "100% · 92 BPM", the tempo the speed
  plays the song at, "about" while it is estimated. With a tempo, the
  slider stops on every whole BPM, and *Slower* and *Faster* (− and =, a
  pedal's too) move a step of the method's tempos, counted from full
  speed (6 BPM on a 120 BPM song: 114, 108), so the coach's next tempo
  is a press away and full speed is always a stop; without one, 5%.
  They are disabled at 25% and 125%, where they'd do nothing.
  The sheet opens saying the tempo is how many times a minute the foot
  taps, that the click follows it when it can and Progress measures
  runs against it, and that it doesn't change how fast the song plays
  (Speed does). Under *Choose the beat* (*Type or tap the tempo* with
  none to list) it lists the tempos, numbers
  first, slowest first, each saying when it's the one: the tempo there
  is ("92 BPM, estimated", or "confirmed"); the
  tempo found again once corrected ("93 BPM, as estimated");
  corrections of the tempo found, each offered only when it gives
  40–240 BPM (a song's beat, from a slow ballad's to the metronome's
  fastest) and rounded once from the tempo found, so going back gives
  it exactly: *half* ("if your foot lands on every other beat at 92, as
  in a ballad with busy hi-hats"),
  *double* ("if your foot lands twice each beat at 92, as in fast
  punk"), *a third* ("every third beat at 120, as in a slow blues") and
  *three times* ("if your foot lands three times each beat at 60, as in
  a waltz where only the 1 was heard"); and, always last, the person's
  own,
  tapped or typed ("104 BPM, your own", or "Your own: tap along, or
  type a tab's tempo below", which opens the field when chosen), so no
  row appears above another while it's clicked. Under them the estimate
  says what it may be off by ("twice or half the beat you'd tap your
  foot to"), or a confirmed tempo "You confirmed this as the beat you'd
  tap your foot to. If it isn't, choose another.", and how to tell:
  with the song's beats found, the click plays the tempo chosen while
  the sheet is open (turned on for it, as the sheet opens or once the
  beats are found, taking over from a metronome running beside the
  song, and put back after, the metronome with it while the song is
  paused and the click left on; a *Click* box beside Tap Tempo, which
  turns the song's click on and off as the player's switch does),
  "Press Space, tap your foot to the song, and choose the tempo that
  clicks once each time your foot lands, not twice or every other
  time. Counting 1 2 3 4, the snare usually hits on 2 and 4" (twice or
  half as fast also lands with the foot, so "lands with your foot"
  can't tell them apart); without, "Press Space, count 1 2 3 4 with the
  song (the snare usually hits on 2 and 4) and tap along below." Either
  adds "In a waltz, count 1 2 3." when a third or three times is
  offered. With no tempo found it says to count and tap the same way,
  "or type the tempo a tab prints (in 6/8 or 12/8, often two thirds of
  it)", as a tab's tempo counts quarter notes where the foot falls on
  dotted ones.
  Under *Tap along*, with the beats found, a line says what the click
  plays: "The click plays 46 BPM."; with the click off, "Tick Click to
  hear the tempo chosen against the song."; and for a tempo the click
  can't play (more than a BPM from the beats found or a third, half,
  twice or three times them), what it plays instead and what to make of
  it: "The click plays the beats found, 92 BPM: it can't play 104.
  Clicking once each time your foot lands? Choose 92. If not, keep
  104." ("Type 89" for a tempo no row lists, as when the beats found
  aren't the estimate), or, far from any of them, "Choose the tempo
  listed that clicks once each time your foot lands." The sheet calls
  them "the beats found" throughout, as the bar does.
  *Tap along*: *Play* on Space, *Tap Tempo* on T; a tempo once three
  gaps between taps agree, a stray or missed tap left out, steadier
  with each tap up to sixteen (the line that best fits them all; the
  metronome's Tap hears only the last five, to follow a player). A tap
  is taken back to full speed when the song is slowed, so a novice taps
  what they hear, and rounded once (94 tapped at 75% is 70.5, never 71
  taken back to 95); a held key's repeats don't count, and a tempo past
  240 or under 40 is refused with a hint to tap once a beat. Taps within
  4% of a tempo listed choose it ("Your taps match 46 BPM, half",
  asking of double or three times whether that's the foot or the
  strums, of half whether that's every beat or just the snare, and of
  a third whether that's every beat or just the first of each bar);
  within 15%, the hint says taps rush or drag and offers it ("104 BPM
  is close to 92: early taps often rush. Keep tapping, or choose 92 and
  listen to the click", or "keep 92 if it clicks once each time your
  foot lands" when it's chosen already; without the beats found, "…so
  92 is likely the beat. Keep tapping, slow and even, to check."); any
  other fills the person's own row, chosen
  only if it was, or if there is no tempo: taps rush, and Return
  shouldn't take one. A row the taps filled, offered and not chosen,
  goes once later taps match a tempo listed, as it was only their
  unsteady start; one typed stays. The hint keeps two lines and says when the taps
  have settled enough to stop ("Choose it above to use it").
  *Tempo chosen:* the tempo chosen sits between − and + (a BPM at a
  time, from the tempo chosen), in a field that opens when clicked, or
  when a digit is pressed, with that digit typed, so a tab's tempo is
  typed straight off the keyboard (digits pressed before the field has
  the keyboard are typed into it too). Typing chooses as it goes, so Return
  uses what is typed; a
  number a correction gives chooses that correction. "88 bpm" reads in
  any case. A tempo no song has is refused with a beep, the field
  staying open, saying what to type ("Over 240 BPM: the tab likely
  counts eighth notes. Type half: 150."). While the field is open,
  Space, T and Escape are the field's; Escape puts back the tempo chosen
  before. A tempo typed within 8% of one estimated replaces what's
  under the tempos: with the beats found and the click the same for
  both, the tempo the click plays for them, "The beats found come at 92
  BPM. A tab's tempo is often rounded, a guess, or from another
  recording: choose 92 to match this recording." ("type 89" where the
  beats found aren't the estimate, though within 8% of it); otherwise
  "Estimated at 92 BPM by listening. A tab's tempo is often rounded, a
  guess, or from another recording: keep 92 unless you're sure of 88."
  Nothing once the click plays the tempo typed: the beats found agree
  with it, as the click's line says. With no tempo, the field is an
  empty box with BPM after it, and − and + wait for one.
  Return uses the tempo chosen (*Use 46 BPM*), or confirms the one
  found (*Sounds Right*; *Keep 92 BPM* while a tempo of the person's
  own is listed but not chosen, so Return plainly isn't using it); a
  confirmed tempo with nothing else chosen
  has *Done* alone, which Escape closes too. The note under the form
  keeps three lines and
  says what a choice does: "Nothing is lost: your best clean run, 90
  BPM, becomes 45 BPM, still 98% of full speed. All 38 runs and tempo
  goals on this song change to match.", or, with nothing chosen,
  "Choosing another tempo moves all 38 runs and tempo goals on this
  song to match." Before the count is read, or with nothing to move, a
  choice says "Any runs and tempo goals on this song change to match: a
  run at 75% of full speed stays at 75%.", true at any count, so the
  note only ever changes into the numbered one, never goes. With no
  tempo found, *Not Now*, and *Use Tempo* once
  one is tapped or typed.
  The journal keeps the song's tempo, the one found and the one
  confirmed (*The data model*), and a run of the song (the steps that
  played it, and reviews of it), a tempo goal on it or its parts and a
  slow-down the coach suggested each as a share of its full speed, so a
  correction is one write, of the tempo confirmed, and every run and
  goal reads anew at the new full speed, for everyone: a run below full
  speed stays below, one at it stays at it. The share is of full speed
  in whole BPM, as shown (93 for a tempo found at 92.5), which the
  player's stops, its BPM shown, the runs and goals kept and their reads
  all count from, so a run read back, past full speed too, is the BPM it
  showed. Every open player takes it,
  and a session under way in any window reads its runs anew.
  *Edit › Undo Change Song Tempo* puts the tempo confirmed before back,
  estimated again if it was (91 halved to 46 comes back as 91, not 92);
  *Redo* saves it again. Undo steps back through the song's changes made
  in this window one at a time, and Redo forward again. Both go when the
  song closes, when its tempo changes in another window or a session,
  and when an undo or redo can't be saved, since they couldn't step past
  it; Try Again then finishes it, and offers no Redo.
  The sheet opens only while the journal is open: the player's window
  shows the journal's screen while it isn't.
  Behind the sheet, the Playback menu's keys that change what the song
  plays (Record, the loop, sections, speed, key, No Guitar, Pick Out a
  Range, Move Accent, the other sheets), and the View menu's that show
  its lanes and panels or zoom it, do nothing, and their items are
  dimmed, as under the player's other sheets. Importing the song again never replaces a
  confirmed tempo with one found afresh; it keeps the new one as the
  tempo found. Runs to the metronome, in a scale or a chord change,
  keep their BPM.
  The click on the song's beats follows the confirmed tempo (or, while
  the sheet is open, the tempo chosen): when that is about a third,
  half, twice or three times the tempo of the beats found in the drums
  (within about 8%, so a tempo confirmed at 44 on beats at 92 clicks
  every other beat, at 46), it plays every third or
  second beat found (from
  the beats struck hardest, *The click* above), or splits each gap
  between them in two or three, the accent counting clicks; otherwise,
  and while the tempo is estimated (a second guess at the same beats),
  it plays the beats as found. The bar's "Click: 92 BPM, on the song's
  beats" is the tempo it plays at, at the song's speed; "on the beats
  found" until the tempo is confirmed, adding "(song's tempo: 88)", at
  the song's speed, when what the click plays is more than a BPM from
  the tempo confirmed, at full speed, so moving Speed never changes
  which it says (at a slower speed the two can round to one number, and
  then it adds nothing), with a tooltip on
  correcting a click twice or half as fast. The chord lane and the tab
  follow the beats found.
- **Groups:** *Working on*, *Able to play*, *Want to learn*. **Status** per
  person and song: Want to learn → Working on → Able to play → Mastered.
  The group *Able to play*, named as the menus name the status, holds
  Able to play and Mastered. Any play after reaching Able to play is a
  **revisit** and is tracked ("Mastered November 20, revisited twice").
  The player shows the four side by side where they fit, else the status
  and *Change…*, beside it or under it, never cut short; below about
  300 points, as beside a session's steps and mixer, the cover goes
  above the song's title and lines, so they take the player's width.
- **Selected song:** *Practice* or *Just play*; time on this song (practice
  and just playing kept apart); *Learn with this song* (its key on the
  circle, on the fretboard, its cards).
- **Player:** sections **suggested** from repeated parts of the audio and
  marked unconfirmed ("Chorus?", dashed) until *Looks right* or edited,
  found once, as the song first opens, beside the person's sections,
  saved since the song opened or waiting for *Try Again*, and never in
  place of them; a failed save of them isn't asked about at Quit, as the
  song's next opening suggests them again. A suggestion's edges fall on
  the bars the click counts in with: each moves to the nearest bar start
  within half a bar, a bar as long as it lasts where the edge lies, where
  the band speeds up or slows down, else stays as found. They are kept
  as found and shown on the bars as they are now, so *Move
  Accent*, Beats in a Bar or the song's tempo moves them with where 1
  falls, and set back as it was shows each where it was; never a
  section the person saved. A change the person makes keeps only what
  it changed: a suggestion confirmed, renamed or met by a section saved
  beside it keeps the edges shown, the others theirs as found. No
  section hides another: a part marked inside another, as a chorus's
  hard bar is, or across where two meet, as "Into Chorus" is, however
  short, sits whole on a row of its own beneath the one around it, named
  and clickable, the strip taking a row more only while one lies inside
  or across another (as many as the nesting needs), growing downward so
  the form row never moves. Rows go by which lies inside which, never by
  which is saved nor by how wide the strip is, so *Looks Right* moves no
  band, and a song with nothing marked inside another has one row at
  every width. Two of the form overlapping by more than a quarter of the
  shorter are across each other, the later on the row beneath; by less,
  they share a row. A band is 24 points long at least where its
  neighbors on its row can give it that, past the 20 a control needs:
  the next starts later, by no more than it has past 24 points, and at
  the strip's end the one before ends earlier the same way; else it is
  clipped where the next starts. A band too short for its name has it
  beside it, in a flag the band runs on into, a line in the outline's
  color where the two meet, as that is where the part starts or ends, or
  cut to its letters ("IC"), or its first letter clipped, never blank or
  "…" alone, the whole name in its help and VoiceOver; a name cut short
  says so where "…" fits ("In…"), as "In" reads as a word. A band whose
  section plays a rig keeps the rig whole, its name cut first ("Gui… ·
  Rig B"), or in its letters ("So·B", "S·B"), never cut itself ("·
  Ri…"), as which sound comes in is what a player needs mid-song. A
  suggestion's "?" is kept after a name cut short ("Ver…?"), and in
  letters goes with two letters or more ("In?"), else the dashes say it
  ("In", never "I?", which reads as the I chord). A section saved
  beside a suggestion, reaching less than a bar into it (a bar of the
  song where it lies, whatever the speed) and more than a bar beyond it,
  moves the suggestion's edge to its own, kept so, as the person's edge
  is on the beat and a guess on the second, and a section found beside
  one saved meets it alike; a pickup or landing spot, across the edge by
  under a bar each side, or inside a suggestion, moves no edge. One
  saved over the same part as a suggestion (each edge within a bar, and
  sharing 80% of the longer) is that suggestion, confirmed with the name
  and edges saved, so the runs looped over it stay its. Removing a
  section removes only it: the suggestion around a part removed stays
  as it was. A click on a band plays it from its start and names it,
  though a part starts with it, for as long as the song stays in it,
  through a part inside it too: a chorus clicked is the section playing
  over its hard bar (*Loop* and ⌘L loop the band named); Next and
  Previous Section step band by band in song order across the rows, the
  longer first where two start together, so every band is reached; and
  VoiceOver reads the bands in that order, each with where it lies and
  which is suggested ("Hard bar, 0:52 to 0:56, inside Chorus
  (suggested)"), the one playing selected. Two questions name a section
  for everything else, each answered in one place: the section of the
  song's form at a moment is the outermost there, never a span saved
  over several (two or more inside it, playing most of it, as "Verse
  and chorus" or the whole song saved), which a part's way out passes
  over too (the Chords guide's sections); the part practiced over a
  stretch, a loop or a run, is the
  innermost of the person's sections holding all of it, else the
  innermost suggestion, else the form's section at its middle. So a miss
  marked after a run over the whole chorus counts to the chorus, not to
  the hard bar in it, and one after a run over the hard bar's loop to
  the hard bar; two of the person's sections overlapping by under a bar
  give the later one there, whatever their lengths. A clean run counts
  for each part of the person's it plays whole: five clean over the
  chorus count toward the hard bar inside it, and toward its step's
  pass, the tempo for next time stepping from the chorus's line, where
  Progress charts them; five on a plain loop playing it whole pass it
  too, though no line charts them. Under the sections,
  the one playing (inside a part's loop, as a part step's from a bar
  before the part to a bar after, each bar as long as it lasts there,
  the part all through the loop, not a section its lead-in or landing
  bar passes through, and its runs are the part's; inside a loop that is
  a section, holding it whole to within a bar past either edge, that
  section all through the loop, not a part marked inside it; elsewhere,
  the band clicked or stepped to while the song stays in it, else the
  innermost of the person's sections under the playhead, the shorter
  where two start together, else the innermost suggestion) with its
  actions on the player, not only in its Control-click menu: *Loop*,
  *Looks Right*, *Rename…* and its rig (*Keep*, the rig that's on, or A
  to D; "Any" read as a rig chosen at random; where the player is too
  narrow for the segments beside their label, as beside a session's
  steps with the mixer open, the label goes above them and they narrow
  to the player), the section named's, though a part inside it with a
  rig of its own plays that one there (*Saved rigs and songs*), or with
  none playing, how to choose one; a section's help gives its whole
  name, where it lies, its times and that a click plays from its start;
  hover shows the time; drag across the waveform to select a passage,
  then *Play selection*, *Loop*, *Save as section…*; with no loop, the
  line under the waveform says so ("To loop a part, drag across it, or
  press [ and ] as it plays."), and once [ marks a start, where it is
  and how to end it ("Loop starts at 0:32.0. Press ] where it ends."),
  beside *Cancel*, which clears the start, as the Playback menu's *Clear
  Loop* (\) does (Escape isn't Cancel's: the tempo and count fields
  cancel typing with it, and a window-wide Escape would take it from
  them), the waveform shading nothing until ] makes the loop; ] at or
  before the start makes none and says so in that line, or under the
  loop's while one is on ("The end has to come after 0:32.0. Play past
  it, then press ]."). VoiceOver hears each of these as the key is
  pressed, and the loop's times as ] sets it, since a key pressed while
  playing moves no focus, with the times and the key in words, as it
  reads "0:32.0" and "]" out mark by mark ("Loop starts at 32 seconds.
  Press the right bracket key where it ends."; "The end has to come
  after 32 seconds. Play past it, then press the right bracket key.";
  "Loop from 32 seconds to 40.5 seconds."). With a loop, the line gives
  the loop's times, the time through it ("2nd time") and *Stop after* 3,
  5 or 10 times, after which Play plays the loop again from its first
  time, as Play at the song's end plays the song again, and so does
  Record, whose take answers that first time; a take ends, kept, as the
  loop moves on from the time it answers, as the loop changes (set,
  cleared, an edge moved, [ or ] inside it, a loop dragged, a part's
  Loop), and where the song is moved elsewhere by anything but Play or
  Record (a click on the waveform, a section), as the rest of it would
  play against the wrong place, and where the person changes the speed
  or the pitch (Slower or Faster, Key, Match Your Tuner, the tuner's A),
  as a take plays along only at the speed and pitch it was recorded at
  (in the count-in, none of the song heard yet, the song counts in again
  at the change), and VoiceOver hears why: "Recording stopped as the
  loop changed. Your take is kept." ([ and ] in one announcement with
  the loop's own), "Recording stopped as the song moved. Your take is
  kept.", "Recording stopped as the Key changed. Your take is kept."; fewer times chosen than the loop has played counts them again,
  the time playing its first; instruments on/off ("Off: you play
  this"), with *No guitar* first in the mixer (and Playback › No Guitar,
  on G, where a pedal reaches it), which turns off Guitar &
  Other for playing the part yourself, its solo too, as a solo keeps a
  muted part heard, the mixer showing the solo saved, so it can be
  taken off, and a change to its strip saving the control changed
  alone, saying what
  it leaves in the one
  sentence used wherever the guitar goes (the player's "The guitar part
  is off" line, the coach's set-up, Play's button, the mixer's footer;
  Progress's last step names the song's guitar instead, as a session
  sets it up; the strip's Mute says "Silences every guitar part, and any
  piano, synths or strings with it"): "Only the drums, bass and vocals play: any piano, synths or
  strings are off too.", in plain words, as "keys" reads as the Key
  control and "goes" as "plays", and short, as it sits beside Bring the
  Guitar Back.
  The four faders come first, together in the stems' order, each named
  above it with its level beside it, "Off" at zero (a part at 3% still
  sounds), so all four show at the window's least height, Guitar &
  Other's among them; then each part's Mute, its Solo (every mixer's
  word, kept; as Solo also names a song's part, its help tag and
  VoiceOver say what it does, "Hear only Drums") and its place, Left,
  Center or Right. The mixer's headers are drawn primary, as the
  grouped form's gray is too faint. The toolbar's
  Mixer is a toggle, which looks pressed while the mixer shows and
  which VoiceOver reads as on or off, as Focus's does. *Pick Out a
  Range* (not "Hear Only", as Solo already means hearing only a part)
  filters the faders to Lows, Low Mids, High Mids or Highs, each saying
  what it holds and its frequencies in a help tag; while one is on, the
  player says so ("Lows only: bass, kick drum and low strings.") with
  *Hear the Whole Song*; its first choice is *Everything*, not "Whole
  Song", which View › Whole Song already names for the zoom. *Match Your
  Tuner* says how far the recording is from A = 440 Hz as a tuner would
  ("It was recorded 23 cents sharp of A = 440 Hz."; within a tuner's 3
  cents, "in tune with A = 440 Hz", never "A440" or "standard pitch",
  which reads as standard tuning), and pulls it to the pitch of A the
  tuner tunes to, saying so when that isn't 440 Hz ("On, it plays in
  tune with your tuner, at A = 442 Hz."). In tune is judged everywhere
  by the tuner's ±3 cents, a recording within it never moved toward a
  pitch; past it, the player moves it to the A this Mac's tuner tunes
  to, the person's own guitar's, while export retunes its mixes to A =
  440 Hz, the pitch other players tune to, whatever this Mac's tuner is
  set to. VoiceOver hears the sentence as the switch's hint. Speed and key;
  metronome.
- A banner says what is being recorded: *Practicing*, *Just playing*,
  *Revisiting a mastered song*, or *In today's session*.

### Import

- Drop or choose M4A, MP3, WAV, FLAC, AIFF or video. While such files
  are dragged over the window its edge lights in the accent color; a
  document, a picture or a link, which Import doesn't take, doesn't
  light it and isn't taken. A file Finder drags is imported from where
  it is; one lent only for the drop, as Mail lends an attachment or
  Voice Memos a recording, is copied as it drops, for Import to read
  later, and the copy is removed as the app quits. A song the drop
  couldn't give, as its app failed to give it or it couldn't be copied,
  is named in the window's notice, which says to save it to a folder
  first and drop it from there ("“Voice Memo” couldn't be read from the
  drop. Save it to a folder first, then drop it from there."); one there
  was no room on the Mac for, where saving it would fail too, is told to
  free up space ("There isn't room on this Mac for “Voice Memo”. Free up
  some space, then drop it again."). The notice waits behind a failure
  the window already shows, said once that is put away.
  A drop none of whose files came through queues nothing and leaves the
  window where it is. An empty list says
  *Drop Songs Here* with *Import Songs…*, which sits above the list once
  it holds a song: one name for it everywhere, the File menu's too.
  Under its explanation, in the primary color, it says what can't be
  imported before it is tried: "Songs that only stream, as from Apple
  Music or Spotify, can't be imported. Choose song files on your
  Mac." An
  Open panel that can't open the files chosen is said in an alert on
  the window, never passed over: "Couldn't Open the Files", "The files
  you chose couldn't be opened. Choose them again, or drag them onto
  this window.", with *Choose Again…* (Return), which opens the panel
  again, and *Cancel*.
- **The separation model**, called the *instrument separator* on screen
  as in Settings › Library ("separation model" was jargon), downloads
  once, when the first song is imported. Its question says what it does
  (it splits each song into drums, bass, vocals and Guitar & Other,
  never promising a guitar-only track), that it takes a few minutes
  while practice goes on, that until it's downloaded the songs wait to
  import, as *Not Now* leaves them, and that no song's audio is ever
  uploaded, with its size on the button ("Download 672.8 MB"); not where it comes
  from, nor a "queue". It shows its progress in sizes, as
  Finder and Safari show a download ("283 MB of 672.8 MB", in the
  primary color, as the download's progress, not a note), once its pace
  is steady about how long is left ("about 3 minutes left", from a rate
  smoothed so one fast moment moves it only part way, each reading
  weighted by the time it covers, so a slowdown is followed), and
  *Pause Download*. Once nothing has come for five seconds, the time
  gives way to "waiting for the connection…" until bytes come again. A paused download
  keeps what came, says so with its progress where it stopped, and
  *Resume Download* carries on from there ("Cancel" read as throwing it
  away). It is the app's, not a window's: one download, shown in every
  window, which *Pause Download* in any of them pauses, and a window that
  asked to download it stops asking once another has begun. Songs added while PracticeKit is
  still looking for it wait, and start once it is found, or ask for it
  once it is found missing. A model that won't load is checked, the
  song importing saying "Checking the instrument separator…" until it
  is: one
  damaged (its files no longer match their checksums) is deleted, and
  the song that met it says so, and to choose Import Again to download
  it again; the songs after it wait, even one already in line for its
  turn in another window, and the window asks to download it again at
  once. One whole is kept, as a download would bring the
  same 672.8 MB again: every song waits for it, the one that met it
  too, each row saying "Waiting for the instrument separator", and only
  the separator's box says it couldn't start, which can happen when the
  Mac is short of memory, with *Try Again*, which starts them all; no
  song fails on it, one alone included. Its files are checked once a
  launch, so trying it again doesn't read them again, but they are
  looked for each time: deleted since, the separator is offered for
  download again. Songs waiting while the separator downloads, or is
  found or checked, say "Waiting for the instrument separator" too. One song separates at a time for the whole app:
  a song in another window waits its turn, its row saying "Waiting for
  the song importing in another window to finish separating…", with
  *Stop*, which stops it at once.
- **Now importing:** cover art and tags from the file, the art made anew
  as a picture chosen is (*Choose Artwork…*), never kept as the file has
  it, and none where it isn't a picture; stages (reading,
  tempo and pitch, separating, saving); each instrument's waveform
  fills in as it is separated, a spinner in its place while it is read,
  with *Listen* when ready (*Stop* while it
  plays, *Listen* again once it is stopped or plays to its end; a track
  that can't be read says "Couldn't be read" in its row, its *Listen*
  dimmed, and under the rows "A track couldn't be read, so it can't be
  played. Separate Again makes the song's tracks again from this
  file.", with *Show in Finder* and *Separate Again…*, which asks as
  the row's Separate Again does, then makes the tracks again from the
  file the row imported, never asking for it, as the player's *Import
  Again…* must, having no file; a sound
  output that won't start is said under the rows, "Your Mac couldn't
  play sound. In Sound settings, choose your speakers or headphones,
  then press Listen again.", beside Open Sound Settings, VoiceOver
  hearing it as it appears); found so far (tempo and pitch), the
  recording's pitch in plain words, from the person's tuner ("a
  little flat" under 20 cents, "flat" from there, "in tune with your
  tuner"), and once the song is in, what the player does, as its Match
  Your Tuner is on or off ("; Match Your Tuner tunes it to your tuner as
  it plays", "; turn on Match Your Tuner to tune it to your tuner"), the
  player's "Recorded 18 cents flat of A = 440 Hz." in its help, with
  the tuner at another A how far from that too ("Recorded in tune with
  A = 440 Hz: 8 cents flat of your tuner's A = 442 Hz."), so the words
  and the figures agree, "A = 440 Hz" never broken across lines, and a
  tempo as "about 92 BPM", as
  one found can be half or double the one played. The
  progress bar sits beside the words, or under them in a row narrower
  than 600 points (the smallest window's), where beside them it
  squeezed the words to one or two a line.
- **Queue:** order, song, file, status (importing, waiting, audio from video,
  already in library and skipped). *Stop* for the song importing until it
  is being saved, which takes seconds and is never stopped partway (one
  waiting for another window to finish saving the same song isn't yet,
  and *Stop* stops it at once); once
  pressed, the row says "Stopping…" until it has, *Stop* kept in place,
  dimmed, so the row doesn't move under the pointer; then "Stopped. Your
  library is as it was." *Don't Import* for one
  waiting its turn (pressed as the song begins, it stops it), and *Remove from List* for a finished one, which
  leaves the song in the library and says so (its help and VoiceOver
  hint). Import again only where it can help: never for a song just
  imported, which would be made the same again, nor a file that isn't
  audio, can't be read or has no sound, which says so instead, with what
  to try: one that isn't audio names the kinds that are, one that can't
  be read asks for another copy ("…such as one saved as M4A or MP3."),
  and a silent one to check it's the file meant, or choose another;
  nor a song protected as
  Apple Music's are (an `.m4p`), which says so as it is added: "This
  song is protected, as songs from Apple Music are, so PracticeKit can't
  read it. Import a copy you own, such as an MP3 or a song bought from
  the iTunes Store." A failure that may not
  happen twice says what to do, naming the row's command: *Import
  Again*, or, for a song the library already has, *Separate Again…*,
  asked first, as "Import Again" there read as making a second copy,
  and asked again after a *Separate Again* stopped or failed, or when
  *Import Again* finds the library has come to have the song since it
  was listed (from another row or window), which turns the row into
  *Separate Again…*. VoiceOver
  says such a song "couldn't be separated again", as the library still
  has it, not "couldn't be imported". *Clear Finished* takes off
  the songs in the library and those that failed for good; a song
  stopped, or one importing again may mend, stays with its command,
  *Import Again* or *Separate Again…*. A song waiting whose file another
  window imports meanwhile isn't separated again as its turn comes: it
  is left alone, as one the library already had when it was added is,
  offering *Separate Again…*. A file that
  became a song of another name says so ("Imported as “Harbor Road 2”,
  beside the Harbor Road already in your library": not "a different
  recording", which a match on name and length can't know), and its
  notification and its skip name that song, as does *Separate Again* on
  one the library already has. A file that isn't there any more (moved,
  or on a disk since disconnected) and a disk that filled each say what
  to do, and can be imported again. A song whose tracks went in but
  not all that goes with them says just that, never that the library is
  as it was, even when Stop came too late: a new song the journal
  couldn't mark ready, its details saved, "The song's tracks are in, but
  it couldn't be added to your songs while your practice history can't
  be saved. Once Try Again opens your practice history, the song is
  added.", with no *Separate Again* and no button of its own: the
  failed save closed the journal, so every window shows its screen,
  whose *Try Again* opens it afresh, and that first look at the
  library lists the song; so *Clear Finished* takes it;
  a song separated again whose artwork couldn't be written, "The new
  tracks are in, but its artwork wasn't saved.", then why and what to
  do ("It couldn't be written in your library. Check that your
  library's folder opens in Finder… Then choose Save Artwork Again."),
  its row's *Save Artwork Again* saving only the artwork from the
  row's file, into the song, never separating it again; the row says
  "Saving its artwork…" beside a spinner meanwhile, its buttons dimmed,
  and *Remove from List* waits, as Quit does. Saved, the row is
  *Imported*, the song's cover drawn anew wherever it shows, and
  VoiceOver says "Harbor Road: its artwork is saved."; not saved, the
  row leads with the result, "Its artwork still wasn't saved.", then
  why and what to do, each naming the button that helps: the file gone
  ("…connect it, then choose Save Artwork Again.") or unreadable just
  now (try once more); the library out of reach (connect its drive);
  the song moved to the Trash ("Put it back (choose it in the
  sidebar's Trash, then Song › Put Back), then choose Save Artwork
  Again."), never its folder
  made again; the song moved out of the library or deleted, which
  turns the row into *Import Again*, to import the file as a new song;
  a full disk; or a folder that can't be written in. A file with no
  artwork now has none to save: the song plays as it is, *Clear
  Finished* takes it, and the row offers *Choose Artwork…*, which asks
  for a picture or a song file in a panel as Song › Choose Artwork…
  does, and points to *Look up missing artwork* in Settings › General.
  The button dims while another song's artwork is asked for, and for
  a song no longer in the library; once the song has artwork, the row
  says so ("The new tracks are in, and it has artwork now.").
- **A song's title** is its file's title tag, else the file's name, and
  *Rename…* in its row's menu changes it; its folder in the library's
  `Songs/` is named for its ID, so a rename moves nothing and its practice
  stays its own. A file of the same title and length is the song already
  there, and skipped; one of another length is a different song, imported
  beside it as "Name 2". A song whose tracks were deleted, or can't be
  measured, is measured by the length its journal keeps, so Import
  again repairs a damaged one. Two windows importing different songs of
  one title at once each make a song of their own.
  Nothing is ever replaced
  without asking: *Separate Again* on a song in the library asks first, and
  makes only its separated tracks again, its old ones kept until the
  new are whole, so Quit, a crash or a power loss partway leaves it
  playable, put right as a window next opens, which says so once in the
  library's banner (seen at launch in every window, as an alert or the
  Import screen isn't), naming the song and, for tracks it could only
  put in the Trash, the name they went under, with *Show in Finder*;
  everything added to it stays
  (sections, chords, tab, lyrics, recordings, mix and speed, Key and
  tuning, a tempo set, practice), at the same times, so it lines up only
  with the same recording, starting at the same point, which the
  question says. Its practice mixes, made from the old tracks, are put
  aside before the new tracks move in, so an export makes them again
  rather than keep them as made, then go to the Trash; on a disk without
  a Trash they stay aside in the song's folder, as "Earlier mixes",
  which Export never reads, and nothing is deleted: Settings › Library
  counts them with the song's mixes, and its *Delete Mixes…* deletes
  them too. The question names the song and says which happens on its
  disk ("…set aside in its “Earlier mixes” folder, which Settings ›
  Library counts and deletes with its mixes."). A song that leaves the
  library as it is separated again isn't made again, checked as the
  first track is written and again just before its folder could be made:
  the row says it was moved to the Trash only when it is there; moved out
  of the library, which folder it is in now, to move it back into
  `Songs`; deleted, that *Import Again* imports the file as a new song. A library
  out of reach, its drive disconnected, is said apart, keeps *Separate
  Again*, and nothing is made where it was.
- **What an import left elsewhere** is never deleted. Another Mac's, in
  a library synced or moved between Macs, or one a PracticeKit that
  keeps its imports differently left (another version or build), stays
  a week, as it may still be importing, even through days asleep; then
  it goes to the Trash whole. Another copy of PracticeKit running on this
  Mac keeps its imports while it runs.
- **Source quality:** a file recorded below 44.1 kHz, an MP3 or AAC under
  192 kbps, or a mono recording gets a note saying the instruments may
  separate less cleanly, and imports anyway; a low bit rate is said
  without "kbps" or "bleed" ("This MP3 is saved at a low quality, so a
  little of each instrument may be heard in the others. A higher-quality
  copy separates better."), and a low sample rate without "kHz", of the
  file, whose rate isn't always the recording's ("This file is saved at
  less than CD quality, so the instruments may separate less
  cleanly."). 48 and 96 kHz files are fine:
  the model runs at 44.1 kHz and the separator resamples.
- *Keep this Mac awake while importing* (worded so in Settings › Library
  too), *Tell me when each song is ready*, whose notification says
  only what is so as the import ends, its title fixed and in title case
  (HIG, *Notifications*), the song named in its sentence, so a long
  title can't push the words out of sight: "Ready to Practice", "Harbor
  Road is in your library.", or, for a new song the journal couldn't
  mark ready, which isn't listed yet, "Not Added to Your Songs Yet",
  "Harbor Road was separated, but it can't be added to your songs until
  your practice history can be saved. Open PracticeKit and click Try
  Again." (`ImportEnding.notice`),
  where it is saved, in words, not a path ("Songs are saved in the
  “PracticeKit” folder in your Music folder."), with *Show in Finder*,
  and, only when the songs waiting don't fit in the space free on the
  library's disk, with what is still to come of the instrument
  separator's download when it comes onto that disk, a warning under it
  saying so, and on which disk: "These songs need about 1.2 GB, and the
  instrument separator's download 673 MB more, but only 800 MB is free
  on this Mac. Move files you don't need to the Trash and empty the
  Trash, or import fewer songs at a time." (for another disk, "free on
  “Music Drive”, where your library is. Move files you don't need from
  it to the Trash and empty the Trash", as a file in the Trash frees
  nothing until it is emptied), with *Open Storage Settings* beside it, which opens System
  Settings › General › Storage, where the Mac shows what takes its
  space and frees it, named as the app's other buttons into System
  Settings are. Storage settings opens on the startup disk, and its
  recommendations and categories free space there alone; another disk
  shows only as a bar under *All Volumes…*, and macOS has no public way
  to open it on one. So a library on another disk is offered that disk
  in Finder instead, its button naming it (*Open “Music Drive” in
  Finder*), not Storage settings, which would open on a disk that isn't
  short (`LibraryLocation.disk()`); a disk that won't say which it is
  gets *Open Storage Settings*, as most libraries are on the Mac
  itself. Need and free aren't listed side by side otherwise, which
  left the sum to the person. The space free is measured as the screen
  shows and after each song, with what was still to come of the
  download then and which disk it is, as one read, so the warning and
  its button never name different disks; what the download brings
  since comes out of it, so the warning stays while the disk is short
  (`ImportSpace.Measured`).
- VoiceOver says each song's import ending, once, on whatever screen is
  showing: "Harbor Road is in your library", or that it couldn't be
  imported and why. A song the person stopped isn't said.

### Export

- *File › Export Practice Mixes…* (⌘E): this song or all songs, the
  format (AAC "plays almost anywhere", never "everywhere"), the first
  four mixes also at 75% (so named, as only those four are slowed),
  equal loudness (−16 LUFS), and *Replace mixes already made* (never
  "Make mixes again that already exist", which hides that it writes over
  them). Equal loudness says under its checkbox what it does, on: "A
  mix with sharp hits, such as drums only, may come out quieter than
  the others, so its hits stay crisp.", and off: "Each instrument stays
  as loud as it is in the recording, so drums only is quieter than no
  guitar.", which says what off means for the mixes a person compares,
  not the record's level. Each takes the room of the longer, so the
  checkbox under it never moves; there is no setting for how far a mix
  is matched. Every mix's true peak, between samples too, is limited to
  −1 dBTP as ITU-R BS.1770 measures it, the ceiling Apple and EBU
  R 128 recommend for audio that will be AAC or MP3, and Spotify for a
  master no louder than −14 LUFS. A mix louder than that, at its own
  level, as only a mix not made equally loud can be, or a side of the
  split mix (below), is limited to −2 dBTP, as Spotify asks of a master that loud, because
  lossy encoding overshoots more on dense, loud audio: −14 LUFS stands
  for that density. The same in every format, as a lossless mix is
  often made AAC later, by syncing it to an iPhone, and a mix should be
  the same audio whichever format was chosen. Matching −16 LUFS never
  pushes a mix's loud moments more than 3 dB past the ceiling: a mix
  whose peaks stand far over its loudness, as drums only from a lightly
  compressed record, is raised, or lowered, only so far, and is left
  quieter, at one loudness wherever it starts, from under −16 LUFS as
  from over it, and the limiter takes at most 3 dB off its hits, as a mastering engineer's
  does on a drum bus, so they keep their snap; only its loudest
  moments, set aside below, lose more. Measured on synthesized drums
  whose hits stand 20–24 dB over their loudness, the mix lands 0.5–4.2
  LU under −16 LUFS, about a LU further under for each dB its hits
  stand further over, a measure and not a bound, and the moments set
  aside lose 5.3–7.4 dB. Matched in full, every hit would lose as much as it stood
  over, 5–9 dB on such a record, and it would still land short. Its peaks
  are those its loud moments reach: the true peaks of its 100 ms
  stretches, a hit across two counted once, its loudest moments set
  aside, as many as 1% of its length in stretches that sound, over
  −70 dBFS as BS.1770 gates silence out (at least its loudest), so a
  stem that plays a fill in a long song keeps its hits too, and a
  count-in, a rimshot, a few hotter hits
  or a separation artifact doesn't hold the whole mix down: the
  limiter takes those. A share, read smoothly between moments, not a
  count, so a slower copy of a mix, longer, is matched as the mix is.
  The gain
  comes down over 5 ms before a peak and recovers with a 100 ms time
  constant, at any depth, so a bass note is turned down, not
  reshaped. Both sides of a mix take one gain, so its stereo image
  holds, but for the split mix's: each side is a mix of its own,
  limited on its own, so the guitar never dips with the band's drums
  when the balance control fades the band out. Each side takes its
  ceiling from its own loudness, as it would measure in both speakers,
  so a loud record's band side takes −2 dBTP, as its no guitar does.
  Made equally loud, the split is matched as a whole, so a band side
  beside a guitar far quieter than it measures up to 3 LU louder on its
  own, and over −14 LUFS takes −2 dBTP. A split whose band's hits reach
  the 3 dB bound measures up to about 2.6 LU under no guitar, as
  BS.1770 counts its band in one speaker, not two, while its band plays
  in its speaker within about 1 dB of no guitar's; it is played with
  the balance control, not beside no guitar, so it isn't matched
  closer.
  *This song* is dimmed with no song chosen. As the choices
  change, the sheet counts and says what they make, each mix named in
  plain words: "Makes 4 mixes of Harbor Road: no guitar, guitar quiet,
  guitar left with the band right, guitar only, drums and bass, guitar
  and drums, drums only, and vocals only; the first four also at 75%
  speed. Keeps the 8 already made. They go in the song's “mixes”
  folder in your library." All songs says "your 3 songs that can play"
  when some can't, and "They go in each song's “mixes” folder".
  What the mixes differ by from the record follows, each on a short
  line of its own behind an information sign, never mid-paragraph,
  where it is missed, naming its songs (up to three, then "and 4
  more"), and only songs with mixes to make. A song recorded in another
  tuning or played with a capo says why, from its tuning, and that its
  mixes are made again for a guitar in standard tuning without a capo:
  "In Harbor Road, the band's capo is at fret 2, so every mix except
  drums only is also made for a guitar in standard tuning without a
  capo." ("Harbor Road is in E♭ standard (half step down), so…"; "…so
  every mix of it except…" among all songs; "Harbor Road and Night
  Drive were recorded in another tuning or with a capo, so every mix of
  them except…"). A song recorded off A = 440 Hz has its mixes put in
  tune with A = 440 Hz, the pitch other players tune to, whatever this
  Mac's tuner is set to: "Harbor Road was recorded 18 cents flat. Its
  mixes are put in tune with A = 440 Hz, to match a guitar tuned with a
  tuner." ("Harbor Road and Night Drive were recorded a little off A =
  440 Hz. Their mixes are put in tune with it, …"; "with a tuner", as
  "by a tuner" reads as a person). With the tuner set to another A in
  Settings › Advanced, the sheet says the mixes don't follow it: "Your
  tuner is set to A = 442 Hz; mixes for other players stay at 440."
  Mixes made before this version of a song 3 to 9 cents off, which
  exports then left at the record's pitch, may be kept: "Harbor Road's
  mixes already made may be at the recording's pitch. Turn on “Replace
  mixes already made” to make them in tune." Mixes kept that were made
  before the song's artwork changed (*Choose Artwork…*, or a cover
  looked up online) are given the new artwork, their sound left as it
  was, counted as made and said apart, as a rename is ("Puts the new
  artwork on 12 mixes made before their song's artwork changed. Their
  sound doesn't change."); a mix made after it is left alone, and so
  are those this export doesn't make: another format's, another
  speed's or key's, which keep the artwork they had until an export of
  theirs, which gives it them. Artwork removed is given to none, as no
  cover is written: the mixes keep the one they had. New
  artwork that can't go on them is never promised: the sheet says why
  instead, and what to do ("Harbor Road's new artwork isn't a picture
  PracticeKit can read, so it can't go on the 3 mixes made before it.
  To change it, choose Harbor Road in the sidebar, then Song › Choose
  Artwork…; the next export gives them the artwork."), and Export has
  nothing to do for it. Artwork
  chosen or found as the export runs reaches the mixes it made too, as
  each song's cover is read as the export reaches it and again once its
  mixes are made. Its end
  says so, as done ("Gave 12 mixes the new artwork.", before a stop:
  "Gave 3 mixes the new artwork. Stopped before any mixes were made."),
  and names a mix that couldn't take it, with what to do, offering
  *Export Again*, which tries that song again, as the sentence asks
  ("Harbor Road's mix “Harbor Road - 1.m4a” doesn't have the new
  artwork, as it couldn't be changed. Click Export Again to try once
  more. If it still can't be, it may be locked: select it in Finder,
  choose File › Get Info, and turn off Locked."): a mix Finder locked
  fails every time, so the note says how to end that, never only to
  try again.
  The sheet opens as tall
  as the window lets it, from a least height that at the smallest
  window ends above the window's bottom, Cancel and Export in reach,
  to 600 points, room for the count and a few notices, and keeps that
  height whatever is chosen, following only the window, so nothing in
  it moves under the pointer as a choice changes what is said: a Mac
  shows a sheet centered in its window, so a sheet grown to fit would
  move its choices up just after the click. What it has no room for
  scrolls, the scroll bar flashing as it begins to and the last line
  fading where more is below, as a trackpad Mac hides its scroll bars
  until a scroll; the last count stays as the next is made, never
  blanking (the format stays radio buttons, as a pop-up has no press
  action the accessibility audit finds). At its
  bottom left, where a Mac dialog keeps its help, *What the File Names
  Mean* (title case, as a Mac button is) opens a popover (Escape closes it, never the sheet behind) on
  what the files' names say that isn't plain
  words (the names keep their short forms), a sentence a line, in
  smaller text, as the people who read the names mostly never see the
  sheet: "“Guitar” in these names means the Guitar
  & Other track, so keys, horns, strings and anything else that isn't
  drums, bass or vocals come and go with the guitar.", "“-12dB” means
  the guitar turned well down, still there to play over.", "“split -
  guitar L, band R” means the guitar in the left ear or speaker and the
  band in the right, so the balance control fades the guitar in and
  out.", "“@75%” means at 75% speed, in the same key." (time-stretched,
  never a tape's slowdown), and, with such a song, its own bracket, a
  semitone a fret: "“[-2 semitones]” means the mix was moved down 2
  semitones (2 frets), for a guitar in standard tuning without a
  capo."; and, for the first song with a tempo, what the BPM is: "“69
  BPM” is the mix's own tempo, at its speed: the 75% mixes of a 92 BPM
  song say 69 BPM." ("“92 BPM” is the song's tempo." with no slower
  mixes), with "The BPM in a name is an estimate until you confirm the
  song's tempo in Song › Song Tempo… (⌥⌘B)." while one isn't. Every mix
  already made says where they are and how to make them again ("Every
  mix of Harbor Road is already made, in the song's “mixes” folder in
  your library. To make them again, turn on “Replace mixes already
  made”."), what Export does to some of them, renaming them or giving
  them new artwork, a paragraph of its own after that ("…To make every
  mix again…"), never read as what Replace does; and what sends them on takes
  Export's place as the default button, as the mixes made are what the
  person came for: *Show in Finder* for one song, and for many *Copy
  Mixes To…*, the end's button (below), which runs the export, making
  none but renaming any made at another tempo, and then the copy, the
  sheet going to the copy's bar and its end (cancelling its panel
  leaves the sheet on its choices, nothing run); Replace brings Export
  back; so do mixes made
  for a tempo the song no longer has (its tempo set or changed since,
  or named by a version that rounded a slowed mix's tempo its own way:
  a name gives the tempo the player says at its speed, 89 BPM for 75%
  of 118, never one of its own),
  counted as made and said apart by what each was named and the tempo
  it shows now, a slowed mix's too where some are among them ("Renames
  12 mixes to show the song's tempo, 76 BPM (57 at 75% speed): 8 named
  with an old tempo and 4 named without one. Their sound doesn't
  change.", "Renames 4 mixes named without a tempo to show…", "…an
  earlier version named with their tempo rounded another way…", never
  "an old tempo" for a tempo that didn't change, "…their song's tempo"
  for many songs, as only a mix's name and tags carry its tempo, never
  "made for a tempo", which says its sound was). Wherever the names
  made or renamed will give a tempo found and not confirmed, a notice
  says it's estimated and how to check it before the names go to other
  players: "Harbor Road's tempo, about 92 BPM, is estimated, and its
  mixes' names give it: choose Check Tempo… to check it first.", its
  Check Tempo… under it closing the sheet and opening Song Tempo for
  the song, where the window plays it; elsewhere "…to check it first,
  choose Cancel, then Song › Song Tempo… (⌥⌘B).", and for many songs
  "Night Drive and Harbor Road have estimated tempos, which their mixes'
  names give: to check them first, choose Cancel, choose each in the
  sidebar, then…". The names keep a plain "92 BPM": a "~" would break
  how the app reads a name's tempo and sort oddly elsewhere. Export
  renames and retags them for the tempo it has
  now, their audio left as it was, and its end says so ("Renamed 8
  mixes for the song's tempo now.", or "Made 4 mixes, and renamed 8
  for the song's tempo now.", "their song's" for several songs);
  with no song that can play, *Import Songs…* takes Export's place,
  closing the sheet for the panel to choose songs, but only once the
  songs are read: until then the sheet says "Reading your songs…" and
  Export is dimmed, as not read isn't none; a song whose files can't be read is
  said not counted. The sheet, its progress and its end ("Made 12
  mixes.") all count mixes, never files; the progress is one bar for
  the whole export, from the mixes counted before it began ("Song 3 of
  14 · 21 of 112 mixes" under "Exporting Harbor Road…"), never a bar
  that refills for each song and so seems to go backwards. While it
  exports, *Stop* is the sheet's way out: it finishes the mix in hand,
  saying "Stopping after this mix…" meanwhile, and keeps the mixes made,
  so exporting again makes only the rest; while it exports or stops,
  the sheet blocks Quit (*Quit saves first, then asks*). A song that couldn't be exported is listed at
  the end with its cause and what to do (a full disk, a folder that
  can't be written in, a song moved to the Trash meanwhile, a song
  separated again meanwhile, whose tracks are checked
  before each mix so none is made from the new ones, and whose mixes
  made from its earlier tracks go to the Trash too, or aside on a disk
  without one, never kept as its own, the sentence saying where ("…so
  the mixes made from its earlier tracks were moved to the Trash.", or
  "…were set aside in an “Earlier mixes” folder in its folder.", or,
  caught before its first mix, "…so it wasn't exported."), then "Export
  it again to make its mixes from the new tracks."; neither a song gone
  nor one separated again is told to import it, only to export it
  again), and, when it
  failed partway, how far it got ("3 of its 8 mixes were made, and are kept."), those
  mixes counted in the bar, which never goes back, and in "Made 12
  mixes."; the rest still export; and the end offers *Export Again*,
  which exports the songs that failed again, as they are now in the
  library, with the same choices, once the cause is put right, making
  only the mixes they still miss (a song gone from the library since is
  said gone, as above, and not exported), and, after *Stop*, where it
  is offered too, the song stopped in hand and those never reached, in
  order, and a song whose mixes couldn't take its new artwork; with "Replace mixes already made" on, it keeps the mixes this
  export made, by name, and replaces only those made before;
  a song's MP3 and M4A mixes carry its cover art (FLAC and WAV carry
  no tags), made anew from its picture as JPEG, or PNG where it is
  partly clear, which every player shows and an MP3's tag takes,
  upright and no larger than 1400 pixels a side, never the cover's own
  bytes, which a library may have kept as they came, and a cover
  that can't be read as a picture is left out of them, the end saying
  so behind an information sign, as the mixes are made and Export Again
  wouldn't change it. It says how to add artwork and put it in the
  mixes made already ("Harbor Road's mixes don't have its artwork, as
  its saved artwork isn't a picture PracticeKit can read. To add one,
  choose Harbor Road in the sidebar, then Song › Choose Artwork…; the
  next export puts it on these mixes."), counting the mixes kept from
  before the artwork changed in, and an end that made none then says
  "No new mixes were needed.", never that every mix was there, nor that
  none was made, which reads as a failure,
  naming the song, as the window may show another once the sheet
  closes; a cover whose file the disk wouldn't give, which
  may be a picture, is said apart, without the advice to choose artwork
  ("Harbor Road's mixes don't have its artwork, as its artwork couldn't
  be read from your library's disk. Check that the disk is connected,
  then export again."); artwork chosen as the export runs that isn't a
  picture is said so too, the mixes keeping the artwork they were made
  with, and a mix made then that couldn't take artwork chosen meanwhile
  is dated before the artwork, so the next export gives it;
  Show in Finder is offered only where there are mixes to show: one
  song's, its mixes folder. Many songs' mixes are each in their own
  song's folder in the library, which Finder can't show together, so
  the end says so ("Each song's mixes are in its own folder in your
  library. To send them on, Copy Mixes To… puts them together in a
  folder you choose.") and offers *Copy Mixes To…* in Show in Finder's
  place: a folder panel (with *New Folder*; its button *Copy*; "Choose
  a folder for the mixes. Each song's mixes go in a folder named for
  the song."), then
  each song's mixes copied into a folder named for its title there
  ("Harbor Road", a second song of the title "Harbor Road 2"), a bar
  meanwhile ("Copying the mixes of Harbor Road…", "21 of 112 mixes")
  with *Stop*, which finishes the mix in hand ("Stopping after copying
  this mix…" meanwhile), and then Finder shows them; the sheet blocks
  Quit while it copies or stops, as above. Nothing in the folder chosen
  is ever replaced,
  as it is the person's, and nothing is asked: a mix the same as
  one there already, under its name or numbered beside a file of its
  name, is left as it is, so copying again adds nothing, and any other
  file of a mix's name is kept, the mix copied beside it numbered as
  Finder's Keep Both numbers it ("Harbor Road - drums only - 120 BPM
  2.m4a"), as is a mix made again since it was last copied, the earlier
  copy maybe one sent on; a mix moves in only where nothing is, in one
  step, never over a file that appeared meanwhile (checked first on a
  disk that can't refuse in that step, as FAT, exFAT and a server's
  can't); a mix is never left half copied, and a song's folder the copy
  made and couldn't use goes only if nothing came into it. Its end is
  said under the export's ("Copied 112 mixes into “Practice Mixes”.",
  "Copied 104 of 112 …", "Stopped after copying 21 of 112 mixes.",
  "Every mix was already there in “Practice Mixes”."), with the mixes
  already there ("8 mixes were already there.") and the files kept,
  naming up to three songs' folders ("In Harbor Road, Morning Light,
  and Night Drive, 3 files there already had mixes' names. They were
  kept, and the new mixes copied beside them, their names ending in a
  number. To send only this export's mixes, click Copy Mixes To… and
  choose an empty folder."), the songs a stopped export never reached,
  left out, as their mixes weren't made, up to three named ("Low Tide
  wasn't exported, as the export was stopped, so its mixes weren't
  copied. Click Export Again, then Copy Mixes To… again."), and a song
  whose mixes couldn't be copied with why
  and what to do ("The mixes of Harbor Road couldn't be copied, as its
  folder in “Practice Mixes” can't be changed. Unlock it in Finder, or
  click Copy Mixes To… and choose another folder."; a full disk ends
  the copy; a folder chosen that can't be changed is said before any
  is copied). *Done*, or Escape, closes the end, nothing being left to
  cancel. While
  any sheet, panel or alert shows on the window, the File and Song menus' commands that
  would show another (*New Setlist…*, *Import Songs…*, *Export Practice
  Mixes…*, *Share Practice Report…*, *Move to Trash…*) are dimmed, as one asked
  for meanwhile kept the first from closing, and so are Session's *Edit
  Plan…*, *Choose Scale…*, *Choose Changes…* and *Choose Part…*, File ›
  *Who's Practicing*, whose switch can ask a question of its own, and
  the Playback and Song items acting on the song behind (*Rename…*,
  *Choose Artwork…*, *Add to Setlist*, *Song Status*); the questions
  that come unasked, whether to download the instrument separator and
  about online lookups for someone chosen in another window, wait until
  their own window shows no sheet, whichever window is in front or
  none is; the separator's is put away as it is answered, and goes
  unanswered once another window downloads it; an export the sheet were
  opened on again would show running, never a second one's choices.

### Journal

- **Left:** a month calendar (dot size is minutes; today's number bold
  in a ring in the label color, not filled with the accent, as the
  person picks the accent and white on a yellow one reads 1.5:1; a
  day's quiz mark blue for the same reason; days still to come without a
  practice mark, where an empty ring read as a day missed, nor days
  before the person's history began, read out as "before you started", so
  a new person's first month isn't a month of days missed (the history
  begins the day they were added, or on an earlier day practiced); a lesson day
  drawn as a full day, with its cap, as the block and the streak count it,
  and read out as "lesson day, counts as a full day", never "no practice";
  every row as tall whatever its days' marks, so marking one moves no row
  under it, though with scroll bars showing the calendar may shift
  sideways as the days listed below grow past the window), then the
  **12-week block** (full and short days, a
  lesson day counting as full, a day without practice a low gray mark,
  so each differs by shape as well as color, in the system's secondary
  gray, at least 3:1 against the window, where a fainter gray
  disappeared; a day still to come left empty, where a gray bar read as
  weeks missed and an outline drew the weeks ahead louder than those
  practiced; read out as "6 days to come", a week ahead as "to come"; the scale worked on and its gate's parts
  passed by the week's end ("2 of 3"; the scale of the week's last pass,
  or the path's next scale), not a tempo, since two notes a click at 60
  outplays one at 80; and the song practiced longest, with its tempo
  for 5 clean in a row as a percent of its full speed ("86%", read out as
  "Harbor Road: 5 clean in a row at 79 of 92 BPM"), Progress's measure,
  since one lucky run would overstate it. Below full speed it is never
  rounded up to 100%, which would read as there; at or past it, "Full"
  (hover and VoiceOver: "96 BPM, past full speed (92)"), as 104% read
  as a figure to beat. The song's name, cut to the week's width, sits
  under the week a new song began (read out as "song Harbor Road, new
  this week"), so a figure that drops for it isn't read as ground lost. Longest, by the time in its
  steps, pauses left out: clean runs favor a song already known and reps
  a short loop, and an older song played faster can't hide the one being
  learned. A step counts its paced time, never its span, which holds
  its pauses and any steps played between its visits: a Stop pressed
  the morning after a lid closed on 40 seconds of a song isn't a night
  of practice on it. The step a session was stopped or quit on (Stop, a
  Quit, its window closing or its person removed, each of which keeps
  the pauses) isn't paced, so it counts the session's practiced time,
  pauses left out, that its paced steps leave, at most its span: those
  40 seconds, not the night, nor none. A step passed through adds
  nothing, nor does any step of a session the app crashed in: its step
  on was never left, so what its paced steps leave of the practiced
  time can't be told to be that step's own.
  On a tie, as only songs whose every step went uncounted can have, the
  week names the song first by its ID, the same song each time. A
  song counts from its step, eyes closed included, cold runs aside, as
  in Progress; a review plays older work, so it isn't counted. Only runs
  of the whole song make its figure, as in Progress. A week of sections
  alone shows its fastest section's share in parentheses ("(78%)", read
  out as "Chorus alone 5 clean in a row at 72 of 92 BPM, the whole song
  not yet"), so section work isn't a lost week nor a clean song; a week
  of plain loops alone has the song's time but no figure. Each row of
  weeks names its lines once, at its left (Week, Days, Scale, Song),
  and a week's figures stand alone, without a symbol each: a symbol in
  every week was too small to read and said the same twelve times. The
  weeks sit in one row when they fit, else in two or three. The legend,
  at callout size, draws each bar as the weeks do, a day without
  practice too, and says what parentheses and no figure mean
  (each cause of no figure on a line of its own), what Full and the
  name under a week mean, that a short day
  under 10 minutes still counts as a practice day, and the scale's
  figure as "how many parts of its test were passed", not "gate parts";
  VoiceOver reads it; it folds under What the bars and numbers mean,
  closed until opened and then kept open, for the person who opened it,
  as once read it's in the way.
  Weeks that hit the goal circled. Under the weeks, a line for each
  figure, named as its row is, says what it is about, by its weeks,
  since a figure alone can't say a new scale began and reads as ground
  lost: "Scale A minor pentatonic, box 1: weeks 1–5, passed in week 5;
  E minor pentatonic, open position: weeks 7–11", and "Song Harbor
  Road: weeks 1–12, full speed in week 11"). A song's weeks run across
  weeks with no song, but another song worked on longest in between,
  even one with no figure, ends them.
- **Right:** days newest first, each **collapsible**. Collapsed: date,
  *Lesson* badge, minutes against plan first and then the runs ("22 of
  30 min planned · 14 clean, 3 misses", and past the plan "40 min, 30
  planned", as "40 of 30" reads as a share: showing up is the habit a
  novice controls, and the 12-week block measures it), a colored dot and words
  for how it felt, goals met, songs, and on a lesson day with a note its
  first line ("Lesson notes: Chorus at 80 BPM"), cut to one line, so the
  week's homework is found without opening the day. Expanded: summary,
  key numbers, goals, what
  happened (time-stamped), the person's notes ("What broke, and what fixed
  it"), teacher comments, and *Mark as Lesson Day* (or *Unmark Lesson
  Day*); on a lesson day, above it, "How was the lesson?" with the same
  Too Hard, About Right and Too Easy, and the badge then reads "Lesson:
  Too Easy"; under it, **Lesson notes**, a label over a text area whose
  prompt asks "What did your teacher ask you to work on or remember?",
  which VoiceOver hears as the field's hint, its edge in the secondary
  label gray, which holds 3:1, not the separator's faint line. Homework
  is a list, so Return starts a new line, as in a reply's comments: a
  field would end at Return and select it all, and the next key wiped
  it. The note is kept as it's typed, each change, as Session Saved's
  note is, so quitting, closing the window or choosing someone else
  loses none of it, and a month read landing as it's typed never puts
  older text back; it never takes the focus by itself, so the page
  keeps Space and Return. A day closed shows the note's first line with
  words ("Lesson notes: Chorus at 80 BPM"). Unmarking a lesson day
  removes the lesson, its rating and note with it (the journal keeps no
  lesson for a day that isn't one), so a lesson with a note asks first,
  from the page, a day's Control-click menu and the Session menu alike:
  "Unmark December 12 as a lesson day?" (or "today"), "Its lesson notes
  will be deleted." (or "Its rating and lesson notes…" once rated), as
  the field calls them, naming the day as on Today or from the calendar
  no open day shows which it is, with *Unmark* and *Cancel*, the
  default, as Return shouldn't delete what the teacher asked for. *Edit
  › Undo Unmark Lesson Day* brings all three back, and Redo unmarks it
  again; *Undo Mark Lesson Day* unmarks a day marked, and Redo marks it
  again. A step whose day changed since, rated, written about, marked
  or unmarked, here or in another window, plays the alert sound and
  leaves it as it is, so Undo never deletes what was given after the
  step. On Today too, while the page shows; VoiceOver hears each
  change ("December 12 marked as a lesson day"). The note stays in the
  journal: a report carries none yet (a report file change, for a
  later release). A day without practice is listed too when it is a lesson
  day, has a Daily Quiz, or was opened from the calendar. Where the
  minutes would be, a lesson day says "Counts as a full day", as the
  block and the streak count it; today, "No practice yet"; any other day,
  "No practice". It opens to the same question and *Mark as Lesson Day*,
  so a lesson on a day without practice can be rated. *Expand all*,
  *Collapse all*. Choosing a calendar day, today or before, opens it, one
  without practice too (the HIG: no command only in a context menu): the
  day scrolls into view and VoiceOver says it opened; one without
  practice asks for its *Mark as Lesson Day* to take the keyboard's
  focus with Keyboard navigation on, the only way a button takes it (a
  hand check: UI tests can't turn it on); with it off the focus stays
  on the calendar. A day
  without practice opened only to look leaves the list as it closes, or
  as the page is left; marked, it stays as a lesson day, and unmarked
  with its row open it stays too, *Mark as Lesson Day* where *Unmark*
  was, so a click made by mistake is put right where it was made. A
  month with nothing of its own keeps "No practice this month yet" above
  such a day until one is marked, and its Start button while the month
  has no practice: who marked a lesson is about to practice. A day
  still to come opens nothing, and its menu's *Mark as Lesson Day* is
  dimmed. Above the days, a reviewer's comment on all a report's days, in
  each month those days touch, set apart as a callout (tinted, with a
  comment symbol), so it doesn't read as one of the days: "Ms. Lee, Nov
  27 – Dec 11:" over what they said, the last day the one the report
  ended in, whether it ran to the next day's start or to when it was
  made.
- **The calendar by keyboard**, as Calendar's month view: its days are
  one control, which Tab reaches once whether Keyboard navigation is on
  or off (each day's button takes no focus of its own). ← and → move a
  day, ↑ and ↓ a week, Page Up and Page Down a month (the same day, or
  the month's last; ⌘← and ⌘→ are the steps'), by date, so the month
  shown follows, and a move scrolls the calendar back into view when a
  day opened below scrolled it away. The day the keyboard is on starts
  at today, and is drawn as chosen while the days have the keyboard, as
  the Mac draws a selection (`.selection`: the accent the person chose,
  gray in a window not in front, its number and marks in the colors
  the system gives text on it), never with a focus ring (the HIG: a
  highlight in a collection, a ring for a field); VoiceOver follows it,
  into a new month once that month shows, and hears it as selected. A
  click on a day gives the days the keyboard, on that day, so an arrow
  pressed next moves from it, never the sidebar's selection. Days still
  to come take it too, so ↓ never jumps a week, but Space or Return on
  one plays the alert sound; on any other day they open it as a click
  does, a day in a month still being read once it shows. The caption
  says "press Tab, then use the arrow keys and Return"; the days' help
  tag and VoiceOver hint name Page Up and Page Down, with fn-↑ and fn-↓,
  as a laptop has no keys of their own. With Keyboard navigation off a
  button takes no focus, so the open day's *Mark as Lesson Day* can't be
  reached by Tab: Session's item does it instead. With it on, a day
  without practice opened from the calendar moves the focus to *Mark as
  Lesson Day*, a lesson day never to *Unmark Lesson Day*, which stays a
  click away.
- **Today**, beside Previous Month and Next Month after the month's
  name, as Calendar has them, and Go › *Today in the Calendar* (⌘T, as
  Calendar's Go to Today; named for the calendar, as *Go to Today*
  opens the Today page) show today's month with the keyboard's day on
  today, the keyboard left where it was, a note being typed too.
- A lesson day is marked from the open day, a calendar day's menu
  (Control-click), or the Session menu: *Mark Today as a Lesson Day*
  (*Unmark Today as a Lesson Day*) on Today or the Journal, or, while
  the Journal calendar's days have the keyboard, the day it's on ("Mark
  Dec 12 as a Lesson Day"), dimmed on a day still to come not marked,
  and dimmed while Today shows a sheet, as the week it changes is
  behind it; the calendar's caption names all three. Each title is a
  verb, as the HIG asks of a button.
- *Share report…* and *Open a report…* in the toolbar.

- **An empty month** says "No practice this month yet. Sessions you
  finish appear here.", with **Start Today's Session**, which goes to
  Today to plan one. Before a month's first read is done, the page
  shows its title alone, as Progress does: never a month not read,
  whose empty rings and sentence would say no practice to someone with
  a history. *Previous Month* and *Next Month* step from the month last
  asked for, not the one still showing, so every click counts while a
  month is read, and a refresh reads the month asked for; VoiceOver
  says the new month once it shows, as the title changes silently. A
  month that can't be read is asked for no more: the one showing stays.

### Progress

- **Empty:** with no practice at all (no practice day, minute of chord
  changes, card, quiz, song placed or scale begun), the page is one
  empty state, "No Practice Yet", with *Start Today's Session*, which
  goes to Today as the empty journal's does, in place of a stack of
  empty charts. A timed minute of changes counts at once, before its
  session ends, as its chart already draws it. Otherwise a chart
  with too little to draw says what fills it, and how far there is to go
  where it needs more than one ("1 of 2 sessions so far"). A chart of the
  range's sessions with none in a range that has a bound, for someone
  who has practiced, says the range had none instead ("No steps
  finished in the last 7 days.", "No practice in the last 30 days.",
  "No sessions said how they felt in the last 12 weeks.", "No reps
  marked in the last 7 days.", "Only 1 session had reps marked in the
  last 7 days; the line needs 2.", "No song or section held 5 clean in
  a row in the last 7 days.", "No chord changes timed in the last 7
  days."): explaining a chart to someone who has used it for years
  reads as a history lost.
- Filters: time range (Last 7 Days, Last 30 Days, Last 12 Weeks, All;
  each but All that many whole days, today among them, never a calendar
  week, which on the week's first day would be one day), at the head
  of the totals and charts it governs, below *Are you getting better?*,
  whose window is fixed and says so. The tempo chart reads the range's
  day summaries, a row a song or section a day, and for each song the
  few days that say how far past full speed it is; All reads every
  session: a few days or sessions at a time, the screen and the app
  free between them. A
  read past half a second shows a bar under the range, filling by the
  sessions read and naming the month it is in ("Reading your practice
  from March 2019…"), and the range picked shows at once; the figures
  change when the read is done. Before the first read is done, the page
  shows its title alone, and the bar under it past half a second: never
  a figure not read, which would say zero to someone with a history. And, for the tempo line, the song or section: *Choose Song or Section…* at the end
  of the chart's title row (the title names it, "Harbor Road – Chorus",
  a dash and not a comma, which a song's name may hold) opens a bordered
  list with a search field, AppKit's own (the magnifier inside, a clear
  button), since the songs grow with the library. The list
  has the keys (arrows, Return), and Edit → Find → Find… (⌘F) moves them
  to the search; a double click or *Choose* charts the
  line, and a search matching none says "Nothing matches".
- **Are you getting better?** The last 7 days, today's included, against
  the 30 days before them, named so with their dates under the heading
  ("Always the last 7 days (Dec 25–31) against the 30 days before them
  (Nov 25–Dec 24), whatever range you choose below."), as a student
  checks the figures against the charts below, whose last 30 days are
  other days; whole days where the person is, each session
  on the day it began where it began, for best clean tempo (first: it answers the question most
  directly), clean reps, cold runs clean, chord changes per minute and
  cards right first time. Best clean tempo takes each song, part, scale or
  change's tempo held for 5 clean runs in a row each day (the slowest of
  the 5, cold runs aside, as the tempo chart draws it; one lucky run would
  overstate it), against that item's own earlier average held, so a scale
  at 60 BPM and a song at 120 count alike; only items held in both spans
  count, and it says so: "…, against their own earlier average". Each
  day gives one value, its items' shares averaged, so the evidence floor
  counts days: a song, its verse and a scale held in one evening are one
  day, never three. A looped section's runs
  are that section's, and a plain loop's are left out, as for goals.
  Chord changes per minute is read the same way: each pair's best minute
  a day, as its chart draws it, against its own earlier days, so a hard
  new pair isn't the old one slipping, and three pairs timed in one
  evening are one day. Cards right first time is
  each day's share of cards answered right the first time they came up
  that day. Each says *Clearly better*, *Better* or *About the same*
  (within the person's normal ups and downs, which it says beside
  figures that differ, under them: "Within your usual ups and downs"),
  the figures behind it
  ("72% → 75% clean", "4 of 6 clean, against 3 of 10 before", "4%
  faster than before"; clean reps adds "as your tempo rose" beside a
  best clean tempo Better or Clearly better, as a clean share steady or
  lower while the tempo climbs is the method working, not a slip) and
  what it is built from, the spans in the
  heading's words ("from 5 days in the last 7 and 9 in the 30
  before"). Below the evidence
  floor it says *Not enough yet* and how far each span is from it ("1
  of 3 sessions in the last 7 days and 4 of 5 in the 30 before, so
  far", "1 of 3 days in the last 7 and …"); with nothing in either
  span, no counts of nothing, but what
  starts it, the goal first and then when it compares. Best clean tempo
  and chord changes, which compare the same items in both spans,
  choose it by which span holds one: none, "To start it, play a song,
  section, scale or chord change 5 times clean in a row in a session,
  then the same one again a week or more later."; the 30 before, one of
  those again ("To start it, play one you held in the 30 days before (a
  song, section, scale or chord change) 5 times clean in a row again, in
  a session."); the last 7 days alone, naming the first day done there,
  "What you played 5 clean in a row on Dec 31 compares once it's a week
  old: to start it, play it 5 clean in a row again on or after Jan 7.",
  as doing it again today can't count yet. While no
  measure has a verdict and none can come yet, one line stands for the
  five, where five rows of *Not enough yet* told a beginner nothing: "Too
  soon to compare. Practice each day and your first comparison comes
  Dec 23.", the first day the last 7 days could hold 3 days of practice
  and the 30 before them 5, practicing each day from today.
- **Totals:** practiced, the day streak ("Survives one missed day a
  week", never "One day off a week keeps it", which reads as an
  instruction to take one; and the longest ever, as the range above it doesn't bound it),
  sessions, songs by status, cards learned, lessons.
- **Charts** (hover for values; a table view for each; a chart over
  days runs along the range's whole days to today, each session on the
  day it began where it began, over All from its
  first day charted and a week at least, marked by day, week or month
  as the span needs and labeled with dates, so one day is one narrow
  bar or dot under its date, never a day spread over clock hours): each day's
  fastest 5 clean runs in a row (the coach's measure, held at the run's
  slowest rep, cold runs aside; one lucky run would overstate it), a song
  at a time, titled as a record, "Fastest 5 clean runs in a row: Harbor
  Road", not as a tempo to play at, and saying under the title what it
  plots: "Each day, the tempo you held for 5 clean runs in a row (if it
  rose during them, the slowest counts), in BPM (beats per minute).",
  never "fastest" beside "slowest", and best clean tempo's evidence
  says the same of it, "Each day's best tempo held for 5 clean runs in
  a row (the tempo the chart below draws; if it rose during them, the
  slowest counts), each song, …", one colon-free clause, as its Not
  enough yet adds one of its own. Its
  full speed (its
  tempo as found, or as corrected in the player) is the goal line, and
  the tempo axis runs from the lower of the slowest point and 80% of
  full speed, rounded down to 10, to the higher of full speed and the
  fastest point, plus 5: not from zero, so a climb from 55 to 76 shows,
  and a 1 BPM wobble near full speed can't fill the plot; its title,
  "Tempo (BPM)", runs along the axis, leaving the top edge to the line
  named there. A day's fastest clean run alone, where it was faster than
  the line, is said on hover and in the values, not drawn: a faint dot
  of the line's own shape under its dot, and a fifth name in the legend,
  said little. The day the song came into Able to play is a dotted vertical
  line two points wide (one fell short of 3:1), "Able to Play" above the
  plot, so whether the tempo held after it shows. What the chart says
  next sits between it and its values, which opening would otherwise
  push it away. Under a song's chart, its sections with a line, under
  "Chart a section on its own; each shows the tempo it last held 5
  clean in a row:", each a button ("Chorus, 72 BPM", which VoiceOver
  reads verb first, "Chart Chorus, held at 72 BPM") that charts its
  own; when a section was held on a later day than the song, it says
  why the song's line stayed still: "Your latest runs in a row were of
  Chorus on its own: Harbor Road's line moves when you play it start to
  finish." Only runs of the whole song make its line: a clean chorus is not a
  clean song. A section worked on, in a step on that part or looped in a
  step on the whole song, has a line of its own against the same full
  speed. The chooser lists them as Today's song picker does: each song
  with its cover art, which charts the whole song, and its sections
  indented beneath it. A song whose whole song has no line yet is listed
  all the same, saying "The whole song isn't 5 clean in a row yet", and
  can't be chosen, so the layout never changes and the missing whole
  run shows. Sections of a song that share a name, as a found song's
  choruses do, say where each starts ("Chorus (1:12)"). A section's
  chart draws its song's line in gray behind it, so the gap shows, calls
  the dashed line "Song's full speed", and says beneath it that the
  section was played on its own and that whether the song can be played
  goes by runs of the whole song, with *Show Whole Song*; once the
  section holds full speed on its latest day, it says so and the next
  step: "Next, play it in context: from the bar before it into the bar
  after, then all of Chorus, then the whole song." for a part inside
  the chorus (of choruses that share the name, numbered as a session's
  steps and the coach number them: "all of Chorus 2"), "…into the bar
  after, then the whole song." for one in no other. A loop is its
  section when it holds the section whole and reaches no more than a
  bar past either edge, as players loop from a beat early to catch a
  pickup or a bar late to land. A plain loop makes no line, as
  it works a passage out rather than measuring it. A run covers what was
  played since the last was marked, on every player of the step, not the
  loop on as Clean or Miss is pressed: the stretch of the last pass
  played through (a loop from its start to its end, or three quarters of
  the song with no loop), so the chorus looped and the loop cleared
  before Clean is the chorus's run, and so is one chorus pass after the
  song listened to through twice on its page, while the song played
  through after four minutes of the chorus is the song's; with no pass
  played through, the stretch played longest. With no loop, a run is the
  whole song's only once the playing has covered three quarters of it
  (Clean comes on the last chord, before a long outro fades), else the
  passage played,
  as a plain loop's (thirty seconds of the intro is no whole-song run,
  and no cold run toward the guitar-off check). With nothing played, the
  loop on decides. Runs in a row are
  back to back: a run over anything else, a loop included, starts the
  count again, as fixing a passage in between would overstate how surely
  it is played. The cold runs and what follows
  full speed are the whole song's. Each day's first cold run of the whole song is a point
  beside the line, in the same color, told apart by shape: a hollow ring
  when clean, wider than the line's dots with a gap, so one at the day's
  held tempo shows around the dot; a hollow square when clean with the
  guitar off; a small gray cross when not clean, never red, as a missed
  cold run is what to work on, and a day without a point is a day
  without one. A day whose cold run was played over a section or a loop
  has no point, as it isn't the song's, but its hover and the values
  under the chart say "cold run played over part of the song" (a loop
  or a section alike). Its legend, under the plot, on one line where it
  fits and one entry a line where it doesn't, names each kind charted in
  the primary color, each mark drawn as the plot draws it (the miss's
  cross heavy, the full speed a dashed rule)
  ("Clean cold run", "Clean cold run, song's guitar off", "Cold run, not
  clean"); hovering a day, and its values, name every number ("Dec 3: 5
  clean runs in a row at 92 BPM; fastest clean run at 96 BPM; cold run
  clean at 80 BPM, with the song's guitar off"), a clean cold run with
  the guitar off that doesn't count saying why ("…; doesn't count yet:
  under full speed", "…; doesn't count: Key moved off the band's key"),
  as its square is drawn alike, and a whole song's day
  without a cold run says "no cold run"; the goal line, gray as a
  reference, is named with its tempo in the legend ("Full speed, 76
  BPM", "Full speed, about 76 BPM" while the song's tempo is estimated,
  as the session says it), as its name in the plot sat on a gridline or a point. Once the whole song holds full speed
  the chart says so, then the step left, which only another day's first
  play can take: "First held at full speed on Dec 6." ("today" for
  today's), the day it was first held, not a streak since, as the line
  may drop below it after; and "Last step: clean cold runs on 2
  different days, each the first time you play it that day. A session
  on the song sets the cold run up for you:
  full speed, the band's key, the song's guitar off. A miss starts the 2
  days over.", the days left said as the coach says them (the song's
  guitar, not the mixer's No guitar, which leaves a solo or a muted part
  as it is, and isn't the whole of it). A cold
  run counts after the day full speed was first held, never that day's,
  which came before it, so the line names that day. A missed cold run at
  full speed with the guitar off starts the days again, so the latest
  must be clean; one slower, with the guitar heard or with Key moved
  neither counts nor starts them again, as it isn't the song in the
  band's key. One counted, it says "Day 1 of 2 counted.", as the coach
  does, and asks for "a clean cold run on another day, the first time you
  play it that day". Both done, it says so behind a seal, "You can play
  Morning Light: 5 clean in a row at full speed, then a clean cold run on
  2 different days.", with a **Mark as Able to Play** button
  until the song is marked; the button reads the song's status as it
  is, so a song marked Mastered meanwhile is never moved back; minutes per day
  against the plan, a dash across each day's bar named "Planned" in the
  legend, its axis up to the first gridline half a step or more above
  the tallest bar or plan, so a hovered day's note sits over them, not
  on them, the note and the values saying a day as the journal does
  ("12 of 15 min planned", "40 min, 25 planned", "12 min, none
  planned"); clean reps
  over a rolling 5 sessions with events marked; how sessions felt by week;
  chord changes per minute per pair, each pair its own color and shape;
  best times to practice (day × time of
  day, an outlined blank, "Blank: no reps marked", where no rep was marked
  Clean or Miss, as a minute of changes or a session left unmarked is
  practice all the same; each rep read against how clean its piece
  usually goes, so a hard piece doesn't mark down the time it's played,
  and each cell colored by how much cleaner or less clean than usual it
  went, blue above and red below, through a pale gray at usual, which
  sits at the legend's middle, "Less clean than usual" to "Cleaner than
  usual", never at the person's overall share on a 0–100 ramp, where
  someone clean 85% of the time saw every cell at the cleaner end; a
  cell under 10 reps drawn paler by how few, at half the scale's reach
  at most, so it's never the loudest on the grid, and dashed, as a pale
  cell also reads as one near usual: "A time with a dashed edge has
  fewer than 10 reps: too few to go by."; each cell with its reps,
  as one rep at 100% says less than forty; the values and VoiceOver
  saying what was counted in reps, beside how many what was played
  there usually goes clean, "23 of 24 clean on 4 days, where what you
  played then usually goes about 20 of 24", never points or an adjusted
  "85% clean"; above the grid, the answer in a line, "In the last 30
  days, you play cleanest on Friday evenings: …", with a star on that
  cell, said there alone, never again in *What we noticed*. A time is
  named only on evidence: reps on 3 different days or more, as one
  good evening is form, not a habit; 20 reps or more, the floor of
  every finding; and cleaner than usual by 10 points and by twice what
  chance alone gives (√Σu(1−u) over the reps, u each rep's piece's
  usual share clean), as the best of up to 28 times on a looser rule
  named one for most players with no time of day cleaner than another.
  Otherwise the line says none stands out yet and what it takes, and
  over the last 7 days, where each time of the week is one day, that
  it's too few to go by, to choose Last 30 Days or longer; drawn once
  reps are marked Clean or Miss at 5 times of the week);
  flash cards (reviewed, right first time,
  Leitner boxes); songs and scales by stage (a scale *Not Started*,
  *Started*, *Passed* or *Passed Again Later*, its latest run from
  memory since passing clean, as a miss from memory is kept alike).
- **What we noticed:** plain findings, each with its evidence: what changed
  after slowing down, breaks versus cold runs, late nights, before and after a
  lesson, and *Not enough yet* where the data is thin. Breaks and lessons
  count days as sessions do, a rep on its session's day, so a sitting past
  midnight is one day of practice; late nights go by the clock.

### Theory and cards

One page, scrolling: at the default window size the circle, the key or
mode beside it and the card fit the first screen, the neck and lessons
below. On a medium window the card goes under the key's text, in its
column; where that column is narrower than the card, under the circle
and the key's text, which stays beside the circle with its chords in
view; on the smallest, under everything. VoiceOver hears the sharps,
flats and naturals of the circles' keys and modes, the chord buttons
and the ladder's rungs as words ("B flat major", "flat 7: F major"), not
as however a voice reads the symbols, and so too the card's words and
the key under the neck; the sentences around them are read as written.
Wherever E♯, B♯, C♭, F♭ or a double sharp or flat shows, on a key's
line, a diamond, a chord's tile or help, a lesson or a card, it says
where it is played, "E♯ (played as F)", one function in the package
building the gloss for all of them. A mode whose own home's major or
minor would need a double sharp or flat is described by its parent's
notes, never named so: F♯ major's seventh mode is "E♯ Locrian", "F♯
major's notes with E♯ (played as F) as home: minor with its 2nd and
5th lowered, to F♯ (♭2) and B (♭5)", never "E♯ minor".

- **Keys or Modes**, a segmented switch in the toolbar, Keys first, as
  a Mac app switches views, with *Keys* and *Modes* in the View menu.
  The view a person left the page on, by the switch, the View menu,
  *Show Its Modes* or a lesson, comes back for them after switching
  people or relaunching; with none ever chosen, the page opens on the
  chapter of the lesson they are on. A song's *Learn This Key* chooses
  its key itself in the view the page is on: on Keys, a minor song's
  minor on the inner ring (A minor, never the C major of its notes), and
  a song in another mode its parent key; on Modes, the key's family from
  its own major or minor (C Ionian for a song in C, A Aeolian for one in
  A minor), never the mode left there under another key's name.
- **Keys: circle of fifths** (major outer, relative minor inner, each
  key's count of sharps or flats outside it: "1♯", "3♭", none for C;
  where its notes are written both ways, both counts, stacked in the
  order the names are, "5♭" over "7♯" by D♭ over C♯, so G♭ never seems
  to have six sharps; VoiceOver hears the counts as the value of the
  major and the minor button alike). The counts sit outside the outer
  outline, as a clock's numerals, and a caption under the circle says
  "Outside each key: its number of sharps or flats.", as "1♯" alone
  read as a degree; while a card asks what the circle shows, the
  caption hides with it. The chosen key's seven chords are shaded where
  they sit, one wedge three places wide (I, IV and V outside; ii, iii
  and vi inside them; vii°, which has no key of its own, innermost
  beside the minor on its root, a button that plays it, read after the
  twelve keys), each written as the key's chord row writes it (F♯
  major's V is C♯, not D♭, and its iii A♯m), and outlined in the label
  color over a faint fill of the accent, so the wedge is told by its
  outline whatever accent the person chose: 15.7:1 against the light
  preview's white and 12.5:1 against the dark window, with blue and
  with yellow alike, never the accent-colored focus ring. VoiceOver
  hears each shaded chord's place before its sharps, "the 5 chord of D
  major". Keys written both ways stand a little shorter, so the bottom
  of the circle, where they sit, never crowds its outlines. Choosing a
  key plays its chord. A minor key, on the inner ring, is chosen as
  itself (Em chooses E minor, never its relative major G) and told from
  its own home like a major: its sharps or flats, its relative major,
  its neighbors on the inner ring ("A minor, a fifth below, and B minor,
  a fifth above. Their chords, Am and Bm, are its iv and v."), the V
  most songs in it play ("Many songs in E minor play B or B7, the V, in
  place of Bm: its D♯ leads up to E."), its seven chords numbered from
  E as the Modes view numbers Aeolian's (i, ii°, ♭III, iv, v, ♭VI,
  ♭VII), its scale over a drone on E and *Hear Em, Am, B7, Em*, home
  through the V7 on every minor home; *Show Its Modes* opens E Aeolian, and Keys shows an Aeolian
  as the minor key it is. Lessons 4 and 5 give the rule for the next one:
  a new sharp is the new key's 7th note, a fifth above the last; a new
  flat its 4th, a fourth above the last, and from B♭ on a key is named by
  its next-to-last flat; lesson 4 says why F♯ major's sixth sharp is E♯,
  played at F's fret: a key writes each letter once. A key written two ways shows its other name
  small, the chosen spelling large (G♭ over F♯ once G♭ major is chosen);
  *Also written F♯ major* beside the key's name chooses the other.
  Beside it: the key, its sharps or flats (one on a letter with no fret
  of its own saying where it's played: "6 sharps: F♯, C♯, G♯, D♯, A♯,
  E♯ (played as F)"; a minor key's V line too, "its F𝄪 (played as G)
  leads up to G♯"), relative minor, its
  neighbors in plain words ("Beside it on the circle: F major, a fifth
  below, and G major, a fifth above. Their chords, F and G, are its IV
  and V."; a chord whose key is written the other way says so: C♯
  major's V is "G♯ (the same as A♭)"), the seven chords (each plays,
  numbered I to vii°, as triads or sevenths by a *Triads* / *Sevenths*
  switch over them, one switch shared with the Modes view; each tile's
  help says it plays, "Hear G", and where its name has no fret of its
  own, where it's played, "Hear C♭ (played as B)", as the tile has no
  room to; under them, "Click a chord to hear it."), *Hear the Scale
  over a Drone* (up and back
  down, over a drone on the tonic, as a mode's scale plays, and through
  the same player: it loops until *Stop the Scale*, another key plays
  its own, and its click, in the same buffer as its notes, is the only
  one, borrowed from the bar's as the Modes view's sounds borrow it,
  where it once clicked 100 BPM against the bar's tempo; its help,
  "Up and down over a steady C", says what a drone is, as the Modes
  view's checkbox, "A steady C (a drone)", does), *Hear C,
  F, G, C* (named by its chords, "I, IV, V, I" in its help), *Hear the
  Four-Chord Loop* (I, V, vi and IV, "C, G, Am and F (I, V, vi, IV): the
  loop of four chords so many songs ride" in its help, named for what
  it is, as two buttons of chords read as one thing twice; a minor
  key's from its home, i, ♭VI, ♭III and ♭VII; a mode has none), *Show
  Its Modes*; "Hear", as the Modes view says it, since "Play" reads as
  homework for the guitarist. Below the buttons, so they stay on the
  first screen, the person's songs in the key's notes (*Your songs
  that use G major's notes*: its relative minor and modes too, under
  the heading the one box that fits over all of them, "Over any of
  these, your minor pentatonic box 1 fits at fret 5: A minor
  pentatonic.", at fret 12 "(or open, from fret 0)" as well, for E
  minor, which most beginners first learn open; a song on another home
  saying where to end its phrases, "(D Mixolydian: end phrases on D)"),
  then
  those with its tonic as home and other notes (*Your other songs on
  G*), each saying after its name what it plays instead of the key's
  notes, "(G Mixolydian: F, not F♯)", "(G minor: B♭, E♭ and F, not B,
  E and F♯)", as two headings alone read as two lists of the same
  songs; five of each until *Show All 9*. Lesson 7 says
  what the numerals mean: upper case major, lower case minor, °
  diminished.
- **Modes: the key's family on the circle.** An arc, edged in the label
  color over a faint fill of the accent as the Keys circle's wedge is
  (with yellow, 15.0:1 against the light preview's white and 12.7:1
  against the dark window), covers the seven notes
  of one major key, each captioned with the mode it starts (F Lydian, C
  Ionian, G Mixolydian…); choosing one moves home and keeps the notes. A
  note on the circle is a key, as on the Keys circle: it shows that key's
  family, from its Ionian (the D beside "Dorian" shows D major's modes).
  Another family turns the arc to it the short way round, so the eye
  follows the seven notes moving, and its captions fade in; with Reduce
  Motion on, both change at once. The shown mode's caption is filled,
  as the ladder fills its rung, and its family's key on the circle only
  ringed, in the label color, a lighter mark: the mode is what the panel beside it shows,
  the key only where its notes come from. The center names home, the mode and the key it shares its notes with
  ("shares its notes with C major", not "C major's notes": the parent
  key is a spelling shortcut, not the sound). Under the circle: "Around
  the arc the notes stay and home moves: one place clockwise is one mode
  darker. Along the row of modes home stays and one note moves: each step
  darker lowers one note, so it shares its notes with the key one step
  counterclockwise, which has one sharp fewer or one flat more." The
  reason, one sharp fewer or one flat more, ties it to the Keys lessons
  on the circle. A second line works the rule on the home shown, each
  count with its kind, as a bare "Phrygian 3" read as a position: "On
  G, darker step by step: G Lydian has 2 sharps, G Ionian 1 sharp, G
  Mixolydian none, G Dorian 1 flat, G Aeolian 2 flats, G Phrygian 3
  flats and G Locrian 4 flats."; where the row writes home anew, the
  rule's count beside it, "C♯ Dorian 5 sharps (as D♭ Dorian, 7 flats)",
  as 5 sharps after 6 flats seemed to break "one flat more". Both lines
  start at the circle's left edge.
  Beside it: the
  mode's name and feel, what it is, and a ladder of the seven modes on the
  same home, each written as it is wherever it is reached, with the
  fewer sharps or flats (G♭ Lydian, then F♯ Ionian, as F♯ major is
  written; the step says *Same home note, written F♯ from here.*),
  brighter to darker, each one note lower than the last (*One
  step darker than G Ionian: F♯ becomes F.*), each rung labeled with the
  mode, its feel ("bluesy major") and the notes that set it apart from
  major or minor on home, with their degrees ("F (♭7)" in G
  Mixolydian, "E (raised 6th)" in G Dorian, in words as a natural sign
  beside a sharp note, F♯ Dorian's D♯, reads as a contradiction; "no
  change" for major and minor), as its lesson and the diamond name
  them, the degrees held together so a narrow rung never breaks inside
  Locrian's "(♭2 ♭5)", and a note written on a letter with no fret of
  its own said after them ("C♭ (♭7), played as B" in D♭ Mixolydian,
  where C♯ home is written D♭), under "Brighter to darker,
  each with the notes that set it apart from major or minor:". The
  note each step lowers was the label once, and read as what made the
  mode: Dorian's step lowers the 3. VoiceOver reads the mode, its feel
  and its notes as the rung shows them ("G Mixolydian, bluesy major: F
  (flat 7)"). Choosing a rung keeps home and moves a
  note, and what was playing plays on in the new mode, so each step is
  heard (a comparison stops on major or minor, which have none). The
  row is one control, one stop on the way round the window, as a
  segmented control is: a rung clicked gives it the keys, and ← and →
  step brighter or darker, as each rung's help says ("Show G Dorian; ←
  and → step brighter or darker, and Space starts the backing chords or
  stops what's playing"), VoiceOver hearing its place, "3 of 7"; ↑, ↓, Home and End scroll the page as
  ever, Space plays and stops as everywhere on the page, and with ⌘,
  ⌥ or ⌃ held the arrows are the app's. Focus shows
  as a table's does: the shown rung in the selection color while the
  row has the keys, and in the unemphasized selection color when it
  doesn't. The shown rung is written as the shown mode is (G♭ major's
  Ionian keeps D♭, not C♯), and the heading names the home and where
  the row writes it the other way, so each rung's note reads against
  it: "Home: D♭, written C♯ from Dorian to Locrian." Each step is measured from the rung beside it, and says
  "from here" only where every darker rung keeps the new name: C♯ major's
  Ionian, between D♭ Lydian and D♭ Mixolydian, is "written C♯ here". Its chords, as triads or
  sevenths, with a diamond
  on the chord the backing plays against home to bring out the mode, and
  a sentence naming the note it holds, in plain words: "The diamond marks
  the F chord: the backing plays it against home because it holds F, the
  note that makes the mode" ("the F chord", since chord and note share a
  name), the row's own chord named beside it with Sevenths on ("the F
  chord (Fmaj7)"), and "Click a chord to hear it." under the row, as on
  Keys. Locrian's is its home chord, diminished ("The diamond
  marks home, Bdim: F, the ♭5, makes the home chord diminished, and no
  other mode's home chord is.", Bm7♭5 with Sevenths on), as the ♭II
  beside it is Phrygian's too. The
  mode's cards name the chord the diamond marks, so the page and a card
  never give two reasons for one mode. The same sounds as the scale step's *Hear what makes it* (backing
  chords, drone, the scale over them, the comparison with major or minor),
  sharing the click the same way: *Hear the Scale over a Drone*, named for
  what it plays over, *Hear G Major, Then G Mixolydian*, named as the
  scale step's is, its title wrapping onto a second line on the
  narrowest panel rather than cut short, and a slash chord in the backing said in words
  under its checkbox ("F/G, an F chord over G in the bass."), a
  respelled root saying where it's played ("C♭/B♭, a C♭ chord (played as
  B) over B♭ in the bass."), a respelled home too (*A steady E♯, played
  as F (a drone)*). Then *Practice G Mixolydian in Today*, which sets
  Today's scale to it, in the path's shape where the path has
  it so its runs count toward the path's gate. A line says where the path
  brings a drilled mode: "Your scale path reaches it after G major", or
  for another home, "Your scale path teaches Mixolydian on G, after G
  major". Where Today writes the mode another way, a line under the
  button says so ("Today writes it A♭ Mixolydian: the same notes as G♯
  Mixolydian."). A mode whose own major or minor would need a double
  sharp or flat compares with the one the circle names (*Hear F Natural
  Minor, Then E♯ Locrian*). Locrian is
  for understanding: it has no
  practice button. Going back to Keys shows the mode's parent key, and
  an Aeolian as its minor key, on the inner ring.
  Space plays and stops the mode's sounds as it plays and pauses a
  song, since Space always plays and pauses and a guitarist's hands are
  on the guitar: with nothing sounding it starts the backing chords,
  which every mode has, and with anything sounding it stops
  it, through the checkboxes, which show it. The Playback menu names
  it for what it does now (*Play Backing Chords*, *Stop Backing
  Chords*), beside the song's *Play*, which is off with no song open;
  in Keys, whose scale stops by its own button, it is off too.
- **Fretboard** under the circle for the chosen key or mode: notes, scale
  degrees or the home chord (a mode's changed notes marked with a
  diamond). A mode adds *Targets*, the notes of the chord playing to land
  on, the rest of the scale faded, following the backing chords bar by
  bar; and *From Pentatonic*, the pentatonic it grows from, named in the
  key, with the notes it adds as squares (Locrian grows from neither):
  its first box bright, the one a player knows, and the rest of the
  scale faded, the neck drawn past the 12th fret where the box runs
  there (D's, from fret 10). A
  key under the neck draws each mark the board shows and says what it
  means: home note (root), finger ("Numbers in the dots are fingers,
  not scale degrees: 1 index, 2 middle, 3 ring, 4 pinky"), the note that
  makes the mode, named with what it changes ("F (♭7): the note that
  turns G major into G Mixolydian"; Dorian's in words, "E (raised 6th)";
  both notes, for Locrian's two), a square, named by the mode that
  adds it, as "the notes the full scale adds" was as true of the
  diamond ("Not in G major pentatonic: added by G Mixolydian"; the
  legend names each added note plainly, "C", not "+C", which reads as C
  augmented), Targets' bright notes ("the chord's notes,
  to land on", the legend naming the chord), open string where one is played, faded
  notes, and "Click any note to hear it". The From Pentatonic legend
  names the shape as players do, a major pentatonic's by its own
  position and the minor box it is: "The major pentatonic's position 1
  (the minor pentatonic's box 2 shape), moved to G, bright. Index finger
  at fret 2, one finger per fret. It adds C, marked by squares, and F,
  the diamond: the ♭7 that makes it Mixolydian. Faded: the rest of the
  scale.", a note drawn wherever the box reaches it; the key, "Bright:
  the pentatonic shape you know". On Keys, the Notes and Degrees views
  draw the key's newest sharp or flat as a diamond, "F♯: the newest
  sharp" in the key under the neck, "E♯ (played as F): the newest
  sharp" in F♯ major, and under it "Diamond: the newest sharp, always
  the key's 7th note, a fret below home." (Degrees: "The diamond is F♯,
  the newest sharp."), each said once; the Home Chord view draws none,
  and C major and A minor have no diamond.
- **Flash card** linked to everything: decks *Due* (the cards answered
  before that are due today, in the day's order so no answer follows from
  the one before, the missed first; a card the page answers waits until
  the page turns, by the rule A Fifth Up leaves such cards out by, a
  mode's own cards beside it too, and beside G Ionian or E Aeolian,
  whose panel shows G major's or E minor's notes and chords, that key's
  as well, as on Keys the cards about the scale it shows as a mode, G
  Ionian or E Aeolian, whose notes its neck shows, so I Knew It never moves up a card read off the page: "1
  due card waits: this page shows its answer. Choose another key on the
  circle to see it. Or learn new cards about D major, …" ("2 due cards
  wait: this page shows their answers. Choose another mode to see
  them." on Modes), with *Choose Another Key* (or *Mode*) the default
  button, turning to the first page clockwise that answers none of the
  cards due, and *Learn New Cards* beside it; never "about G major",
  as a card G answers, "What is the IV chord in D major?", waits beside
  it too; turned to G major, a card that asks about it
  gives way to the next), *A Fifth Up*, named for its key or
  mode ("D major" beside G major, and beside E minor at its place, as
  every key card is about a major key; "D Mixolydian" beside G
  Mixolydian)
  as "a fifth up" is a term before the lesson that teaches it (the key
  or mode a fifth up from the one on the page, spelled by letter as the
  page's neighbors are, so the answer is never on the page; a key's
  leaves out any card naming the page's key, beside its other name too,
  or whose answer is its home chord, which the page answers: G major's
  neighbors line answers "a fifth above G major?", its own key "a fifth
  below D major?", and its I chord "the IV chord in D major?"; a mode's
  asks what changes, its parent key, its chords, its notes ("Which
  notes are in D Mixolydian?", "D E F♯ G A B C"), the pentatonic it
  grows from in one question ("D Mixolydian is D major pentatonic plus
  which two notes?", "G and C"; none for Locrian), and where each note
  that makes it sits on the low E string from its home there, "On the
  low E string, A is at fret 5. Where is F♯, the raised 6th that makes A
  Dorian?" answered "Fret 2, 3 frets below A", the fret nearest home, a
  shape the hand learns; where its cards write the key or mode the
  other way from the page's circle, a line under the decks says so
  once, as every card names its key and answers right: "Some of these
  cards write it F♯ major: the same notes as G♭ major." beside C♭
  major, "These cards write it D♭ Mixolydian: the same notes as C♯
  Mixolydian." beside F♯ Mixolydian, the deck titled as its cards spell
  it), *Which Mode*
  (a drone, then the scale up and down or the mode's backing chords over
  it: which mode? Each showing draws one of the twelve homes, never the
  one just heard, and one of the two sounds, so neither names the mode:
  "Listen: a drone on D, then chords over it. Which mode?" A black key's
  drone goes by both names ("a drone on D♭/C♯"), since each mode spells
  its home as its parent key does and one spelling would give it away;
  the answer spells it so, "D Dorian: minor with B, the raised 6th"
  (sentences say Dorian's 6th in words, as a natural sign beside a
  sharp note, F♯ Dorian's D♯, reads as a contradiction; its dot in the
  Degrees view reads 6, a degree against major as every dot's is, and
  the legend says why it is a change: "marked 6 as in major, where
  minor has ♭6"); Play
  the Sound repeats the same until it's answered. And what makes each
  one; in the day's order, so the order never names it either),
  *Fretboard* (the natural notes to
  fret 12, an open string named by its number, in an order of the day so
  no answer follows from the one before; the cards due first, those
  missed lately before the rest, then the new ones from the low E string
  and then the A string, where a beginner learns root notes, then the
  high e, the low E's notes, then D and G, their octaves, then B, on
  each string the landmarks first (open, 3, 5, 7, 9 and 12), then the
  rest, an order kept while the deck is open; its answer counts up
  from the nearest landmark below with a natural note, each note at
  its fret, as a bare "(4)" read as a degree: "From the open string, E:
  F (fret 1), F♯ (fret 2), G (fret 3).", "Fret 12 is the open string's
  A, an octave up.", the note a string is tuned to adding "It's the
  next thinner string's open note, as you tune.", and a high e "The
  same as the low E string, two octaves up."; while a Fretboard card is
  up, in any deck, the neck shows only its place, "The card's place on the
  neck", with no other notes to count from and no home ring: a question
  mark and the strings numbered 6 to 1 while it asks, as the letters would
  answer an open string, then the note's name with the answer; the view's
  switch waits, and a line says to choose another deck to see the key;
  likewise the circle of fifths hides, "The circle is hidden until you
  show the answer.", while a card asks a key a fifth from another or a
  relative minor, which it would answer),
  *Chord Notes* ("Which notes are in the D chord?", answered "D F♯ A
  (root, 3rd, 5th)", ♭3rd in a minor chord; the cards due first, then the
  new ones from the open chords a beginner plays first, E, Em, A, Am, D,
  Dm, G and C, then the rest, each group in the day's order, then twelve
  7 chords, the open ones first, E7, A7, D7, G7, C7 and B7, "A C♯ E G
  (root, 3rd, 5th, ♭7th)", named "Notes in 7 chords (E7, A7…)", not
  "seventh chords", as the Keys row's Sevenths show maj7, m7 and m7♭5
  too and these ask only the 7 chord; each card
  plays its notes 500 ms apart, then the chord; until Keys lesson 7 is
  done, "Best after Keys lesson 7, “Chords that live in a key”. You can
  answer these now; this is only advice."), *Intervals* (by ear and by
  size, lesson 3's, in the day's order too: "How many half steps
  (frets) are in a minor second?", "1 (1 fret)", in the word the
  lessons teach, never "semitones"; by ear, the line under the answer
  names lesson 3's tune, "7 frets: the leap that starts “Twinkle,
  Twinkle, Little Star”"). The "IV and V in each key" cards ask no I
  chord, and each answer counts up the key to it, "D E F♯ G: the 4th
  note of D major". The decks list in a beginner's order, Due,
  Fretboard, Chord Notes, Intervals, A Fifth Up, Which Mode, and under
  them the deck chosen says how much of it is learned, a card in the
  weekly box, as Progress's *Cards learned* counts it: "Fretboard: 14 of
  48 learned" (Due says nothing). A deck's advice comes after the
  card's prompt, where VoiceOver reads it next: Chord Notes' above, and
  Which Mode's, "Best after the Modes lessons. You can answer these
  now; this is only advice.", until every Modes lesson is done. A deck keeps the order of the
  day it was chosen while it's open, and the card asked, its question or
  its answer, while the person is on another page or in a session and
  back, unless it was answered elsewhere; on a new day it is dealt again
  in that day's order. Each card says where it stands in
  its deck, "3 of 12" beside its box (Due counts the cards answered with
  those left, so its count holds as each leaves); a deck asks each card
  once and stops there, a place to stop, rather than start again, which
  never said it was done: "That's all 12 Intervals cards, each asked
  once. Go again, or choose another deck above." with *Go Again*
  (Return), which deals it again in a new order, the cards that pass
  said Not Yet to first, so a second pass is answered from the card, not
  from where it sits (A Fifth Up keeps its own order only the first time
  through). Due ends as it
  empties, on its nothing-due sentence. *Play the
  sound* on every card; ear-training cards play an interval, a scale over
  a drone, or a mode's backing chords, and play as they come on the
  person's own action (a deck chosen, once the choice settles for 0.3
  seconds, so arrowing through the decks plays nothing on the way;
  *Go Again*; the card before answered), never as the page opens, nor
  under VoiceOver, which reads the prompt as the card comes, *Play the
  Sound* after it playing it; a card's sound stops whatever played
  before it. Leitner boxes: box 1 daily, box 2 every 3 days,
  box 3 weekly, a card there learned; right moves a card due up a box, right before it is due
  keeps its box (a deck answered over again in one sitting doesn't carry
  its cards to weekly), wrong goes back to box 1. Return shows
  the answer and then means *I Knew It*, Delete *Not Yet*, except while
  a session counts runs, when they stay Clean and Miss; a pedal set to
  Clean or Miss does the same, Return's and Delete's, on the card in
  the window in front when no session takes it; each button
  shows its key beside it as a key cap (↩ Return, ⌫ Delete, P for *Play
  the Sound*), the symbols alone where the names don't fit and the
  pair one above the other where neither does, and names it in its
  help tag, "Show Answer (Return)", none where a session holds the key. VoiceOver follows
  the card, by button, key or menu: to the answer as it shows, then to
  the next prompt, never left on a button that's gone. With nothing
  due, the card offers a way on (Return), not only a sentence: to
  someone who has answered no card, "You haven't learned any cards yet.
  Start with the notes on the low E string, where G, E and Em have their
  root." (not "most chords": C, A and D have theirs on other strings)
  and *Start Fretboard Cards*; to someone caught up, "No cards are
  due. Learn new cards about D major, the next key clockwise, or choose
  another deck above.", how many come back tomorrow, "6 cards come back
  tomorrow." (nothing with none coming), and *Learn New Cards*, which opens the deck a
  fifth up. Beside E minor, whose next key clockwise is B minor, it says
  "D major, the major key a fifth above G major", as the deck's cards
  stay D major's; on Modes, "D Mixolydian, the same mode a fifth up". A *Flash Cards* heading names the card, its decks above its
  panel on the page's background, where their circles show. The Cards
  menu holds the card's buttons with their keys: Return's item named
  for what it does now (*Show Answer*, *I Knew It*, *Start Fretboard
  Cards*, *Choose Another Key* or *Mode*, *Learn New Cards*, *Go Again*
  or *Try Again*), *Not Yet* (Delete) and *Play the Sound* (P, to hear it again
  with both hands on the guitar). While a session takes Return or Delete
  (counting runs, or a review's Kept Going and Where It Slipped), the
  card and the menu give up that key and keep their buttons for the
  pointer; behind a sheet the keys answer nothing. A card asked stays
  until it is answered, and an answer goes to the card whose answer
  shows, even if another has come due since. While the person's cards
  can't be read from the journal, as after an answer whose read failed,
  none is asked, so no answer is saved from box 1, which would send a
  weekly card back to daily. The card shows not an empty deck, which
  would say nothing is due, nor *Start Fretboard Cards*, as to someone
  who never began, but "Your flash cards couldn't be read, so none can
  be asked until they are." with *Try Again* (Return), which asks the
  next card once they are.
- **Lessons**, one list, the Keys chapter then the Modes chapter, each
  numbered within its chapter, in columns that wrap to the window, and
  the chosen lesson's text; choosing a lesson shows its chapter's view,
  and the toolbar's switch changes only the view, never the lesson
  chosen. They sit under the circle, the card and the neck, past the
  fold of most windows, as above them they would push the card, whose
  button Return presses, out of sight; so the top of the page, under
  its title, names the next lesson, "Next lesson: The major scale's
  steps (Keys, lesson 2)", the path's on Keys and the first Modes
  lesson not done on Modes, with *Show Lesson*, which chooses it,
  scrolls to its text, and moves VoiceOver there and the keyboard to
  its row. Each lesson's mark is a check when done, an
  arrow when next and a dashed ring not yet, never a radio button's
  ring, as a lesson is opened, not one choice of several; and its
  *Hear* button is a plain one, the card's being the page's one default
  button. Lessons point at
  the circle, the fretboard or the songs. Each lesson teaches what the
  later ones lean on: lesson 1 the whole step, and E to F and B to C a
  half step with nothing between, so the low E string can be named, a
  neck under its text showing the natural notes to fret 12 with E, F, B
  and C as diamonds, as the page's neck shows only the key chosen, where
  fret 1's F and fret 4's G♯ are blank in G major, its key saying why a
  fret is blank ("Blank fret: a sharp or flat, between two letters"),
  and its names hidden, as the page's neck's are, while a Fretboard card
  asks;
  lesson 2 the major scale's steps, W-W-H-W-W-W-H, its notes numbered
  1 to 7 from home, as the intervals take their names from those
  numbers and the sharps' lesson leans on "the new key's 7th note"; it
  ties itself to lesson 1 (C major is the natural notes, lesson 1's E
  to F and B to C its 3 to 4 and 7 to 8, the same steps from G needing
  F♯, not G♭, because a key writes each letter once, which is why G
  major has a sharp), and draws the scale up the low E string from the open string, E
  major to fret 12, its notes numbered 1 to 8 with W or H over each
  step, heard with *Hear E Major Up the Low E String*; lesson 3 the
  intervals, named by the scale's numbers, the fourth and the minor
  third too, each sound named by a tune ("Twinkle, Twinkle", "Here
  Comes the Bride", "When the Saints", "Greensleeves"); a lesson on
  the relative minor, the inner ring, before chords, lesson 6, which
  names the scale ("natural minor, the plain minor scale"), plays it
  with *Hear G Major's Notes over G, Then over E* (G major up and down
  over a drone on G, then from E over a drone on E), and leaves
  the numerals ("Em is G major's vi") to the next; lesson 7 builds a
  chord from 1, 3 and 5, a triad, and with the 7 a seventh chord, which
  Sevenths over the chord row shows (Gmaj7 on I, D7 on V; a chord
  written 7 alone has a ♭7th, a fret below the 7th of its root's own
  major scale, "D major's 7th is C♯, so D7 holds C, G major's own note,
  which is why D7 fits G as its V", and one written maj7 that scale's
  7th itself, "Gmaj7 holds F♯"), says the 3 is 4 frets from the 1 in a major
  chord and 3 in a minor one, names the vi as the relative minor's
  home chord, numbers a minor key's chords against the major on its
  home (E minor's G, C and D are ♭III, ♭VI and ♭VII, a fret below E
  major's G♯, C♯ and D♯), and gives I, IV, V, I to play with open chords in G, D
  and A (G – C – D – G, D – G – A – D, A – D – E – A), naming *Hear the
  Four-Chord Loop*, I, V, vi and IV; lesson 8 has a
  task, finding home on the E and A strings and sliding a shape there,
  from the one shape the Keys lessons lean on: A minor pentatonic box
  1, slid from fret 5 to fret 3, is G minor pentatonic; lesson 9, *Find
  a song's key*, finds the chord a song rests on and the key whose
  chord row holds its chords, never as a rule from the chords alone: "A
  song that plays G, C, D and Em and keeps coming back to G is in G
  major … One that keeps coming back to Em is in E minor, the same row
  from E. One chord outside the row, as E or E7 in a song in A minor
  (the major V, its G♯ pulling up to A), doesn't change the key.", then
  tried on one of the person's songs. The eight
  Modes lessons run from
  one note changed on the same home to the family on the circle, told on
  the home shown, a mode's own lesson opening on the sentence that names
  its home ("G Mixolydian is G major with F♯ lowered to F: the notes of
  C major, with G as home.") and saying a term where it first counts
  ("major's leading tone, F♯, a half step under G and pulling up to
  it"), Mixolydian, Dorian, Lydian and Phrygian each with a lesson of
  its own, a song with its own home named, so no one plays G Mixolydian
  over a song in D ("“Sweet Home Alabama”, often heard as D
  Mixolydian", "“Oye Como Va”, in A Dorian", "“Dreams” is often heard as
  F Lydian", "“Wherever I May Roam”, in E Phrygian"), and a thing to play, which names the checkbox that starts it
  ("Turn on Backing chords (Space)", as "play the backing chords" read
  as an order to strum them; the first lesson's "Turn on A steady G (a
  drone)"), then *Find a song's mode by one chord*,
  which names them all, each telltale chord with where it sits ("an A
  major chord (II, a whole step above, where major has Am)", "a C major
  chord (IV, where minor has Cm)"; its II means Lydian only when it rocks back
  home; one that moves on to V is just leading there; a minor song's
  major V "is only minor's pull home, not a mode"); Locrian's lesson
  writes ø7 beside m7♭5, as half-diminished; the family lesson opens
  "The key a mode shares its notes with is a shortcut for spelling, not
  for the sound"; five have a button that shows the mode and plays it
  after major or minor, or over its chords. Keys lesson 3's button,
  *Hear a Fifth, Then a Major Third*, plucks them on the low E string
  (open, fret 7; open, fret 4) without leaving Keys, and its text adds
  the power chord: a fifth is also 2 frets up on the next thinner string
  (3 from the G string to the B). Keys then Modes is one path:
  a lesson is done when the person ticks *Lesson done* under its text (nothing
  is inferred), the first lesson not done is *Next*, one across both
  chapters, and the page opens on it. The modes never lock; advice
  names what they are built from, where a mode is chosen: "Best after the
  Keys lessons, A minor pentatonic (box 1), G major pentatonic
  (position 1), G major (open position), A natural minor (position 1)
  and C major (position 1). You can start the modes now; this is only
  advice.": the boxes, then the major or minor each of the path's modes
  changes a note of, and that they can be started now, as "best after"
  alone read as a lock ("open now" read as the open position). Once
  some are done, each is still
  named once: "Best after the Keys lessons and five scales. Done: the
  Keys lessons. Still to do: A minor pentatonic (box 1), …", over
  the Modes lessons
  and above the mode panel's Practice button, and in Choose Scale's
  preview when a mode is chosen, where room is short, as only what is
  left ("Modes are best after: …"). Done, it goes.

### Setlists

A person's ordered lists of songs (#8). *New Setlist…* names one; *Add
Songs…*, a song's *Add to Setlist* menu or *Song › Add to Setlist* (for
the song the window shows) fills it; songs can be dragged
into order or moved with the context menu (and VoiceOver actions). Each
row says, under the song's name, what the guitar needs changed from the
song before that plays (standard with no capo before the first): "Retune
to Drop D, capo on 1", "Capo on 2", "Move the capo to 3", "Capo off", or
as it stays ("Guitar: Drop D, capo 1"); then the key and tempo in the
player's words, "Key: A (up 2 frets) · about 78 BPM (85%)". The guitar is
the one that plays the band's shapes along with the song as Key moved it:
the band's capo moved with the song (none below the nut), and standard
wherever Key makes up for the song's tuning (an E♭-standard song moved up
2 frets is standard with capo 1).
*Play Setlist* opens each song with its own mix, speed and key and plays
it, and *Play at Full Speed* plays every song at 100%, as at a gig,
keeping the speed saved for each (a speed changed during the run is for
the run). When a song ends, the next opens after a four-second countdown
(Play skips it), unless the guitar needs changing for it: then it waits,
saying what to change ("Next: Morning Light. Retune to Drop D, capo on 1,
then press Play Next."), as no one retunes in four seconds. The first song
waits the same way when the guitar in standard tuning without a capo
needs changing for it, and *Play Again* after the last song when the
first needs a change from it. Each song that starts sets the player's
tuning and capo to its guitar, so its chords, notes and tab name the
shapes in the person's hands. A banner over the
player says where the run is ("Song 1 of 3 · Friday Night", the name cut
short before the count, and the next song with what it needs), with *Next
Song* to move on at once and *Stop Setlist* (Escape) to stop the song and
leave; *Next Song* to a song that needs the guitar changed pauses the song
and waits for Play. After the last song ("All 3 songs played"), *Play
Again* starts from the top and *Done* (Escape) leaves. A stopped run moves
on no more.
The Playback menu has *Next Song in Setlist* and *Stop Setlist* too,
Escape left to the banner so it still closes a popover. Going anywhere
else ends the run. Each song's time is kept as playing time, as playing it
from the library is. With none yet, the screen says
*No Setlists Yet* ("A setlist plays songs one after another, each at its
own speed and instrument volumes.", never "mix", which reads as a DJ's)
with *New Setlist…*, which sits under the list once
there is one. *File › New Setlist…* (⌥⌘N) does the same from any screen:
it goes to Setlists and asks for the name, so the key is in the menu bar
as every key is.

### Daily Quiz

Ten questions a day, once a day, drilling what Theory and cards teaches
(`docs/quiz-bank.md` lists the bank; decisions of 2026-12-04):

- **Topics and ranks:** Fretboard, Keys & Scales, Circle of Fifths, Chords
  and Ear Training, each at Beginner, Developing, Intermediate, Advanced or
  Expert. Every question shows its rank and topic.
- **Adapting, like the GRE:** each topic has an Elo rating (start 800;
  questions rated 800 to 1600 by rank; K 48 for a topic's first 20 answers,
  then 32). Each question is chosen when it is reached, near the rating as
  today's answers have moved it, so it gets harder after a right answer and
  easier after a miss. The shown rank is the rating's band (Developing from
  900, then every 200), never more than one below the best reached.
- **The day's ten:** every topic once near its rating, two more for the
  topics doing worst lately, and three reviews of earlier misses and
  long-unseen questions. At most three never-seen questions a day while
  familiar ones wait; flash cards learned to box 2 count as seen, and a
  quiz answer moves its flash card's box.
- **Answers:** True/False for a claim to judge; the two answers a question
  names, in its order, when it asks which ("Is the second note higher or
  lower?": Higher, Lower), so the answer reads as the question asks; or
  four choices (three wrong ones drawn from each question's plausible
  pool); keys 1 to 4, or T and F, each choice in the Answer menu under
  its key (*Choice 1* to *Choice 4*, *True* and *False*, dimmed while no
  question asks); Return for next; Space replays a sound. Answered, each
  choice's mark sits beside its words, a wrong pick a filled cross, said
  "Your answer, not right", as the results list's misses are filled
  crosses beside its filled checks; a chord's notes stay on one line in
  a prompt or a why, and a shape's why reads the box low string to
  high, "Reading the chord box, low string to high: C, E, G, C, E." Straight after each answer: right, or the answer
  and why; a major-or-minor chord missed offers *Hear Major, Then Minor*,
  the same chord both ways on its root, the contrast a teacher plays.
- **Necks:** a chord's shape shown on the neck crosses the strings it
  leaves unplayed and draws a finger laid across strings as one bar with
  its finger once, as a chord box does. A neck starts at the nut whenever
  its dots reach down to fret 5, as the warm-up's does too; higher up, its
  fret numbers say where it starts. A neck names its strings, so an open
  string's note is asked by the string's number, as its flash card asks
  it ("the open 6th string (the thickest)"), with no neck shown.
- **Once a day:** Start uses up the day. Leaving the row, the window or the
  app, switching person or the Mac sleeping ends the quiz; questions not
  reached count as wrong in the score, but don't move the rating. The
  start says so before the day is used ("One quiz a day. Leaving the
  quiz before the end finishes it for today, and any question you
  haven't answered counts as missed.", never an exam's "one try"), and the results say how many ("The 9
  questions you didn't answer count as missed in today's score, but
  don't change your rating"). A quiz the app quit in the middle of, with
  no leaving to keep the rest, reads the same: stopped after the
  questions answered, the rest missed, never a score out of fewer.
- **Time:** hidden while answering; never punished. A right answer earns
  10 × rank (Beginner 10 to Expert 50), and 50% more within 10 seconds
  or 25% more within 20, as the results say it (for the first 7 quiz
  days; after them folded under *How points work*, where read daily it
  was noise). A question heard is
  timed from its last playing, so listening again, the habit an ear
  question wants, never costs the bonus. The rule ends "Speed adds bonus
  points but never lowers your rating", which time never touches.
- **Ranks on questions:** each question's badge says "Beginner
  question", not "Beginner", which reads as the player's own level. A
  Beginner chord question offers no suspended chord among its choices
  ("Esus4" beside E names a chord a beginner hasn't met).
- **Results:** score out of 10, or for a quiz left early how far it got
  ("Stopped after 1 question: 1 right"), then points, time, streak (by
  the practice streak's rule, one day off a week being fine: "Quiz
  streak: 5 days", "Longest: 8 days", perfect 10s; before the quiz,
  "Missing one day a week won't break it."), every question with its answer
  and why (first, as it is what a learner acts on), each topic's rating
  chart with
  its rank and today's change under its title, said against the ranks,
  never in points ("Intermediate ↑ Up today, nearer Advanced"; "Down a
  little today, still Intermediate"; "Up today, into Advanced"; the
  arrow green up and gray down, "Up" saying what it means); a rank kept
  above its rating's band, one below the best reached, says so under
  it ("Kept at Intermediate: a bad day can't drop you more than one rank
  below your best."), as its line sits in the band below;
  the charts name where each rank begins, Beginner at the foot, not the
  rating's raw numbers, which mean nothing to a novice, and share one
  scale, so equal slopes are equal changes;
  the last 30 days' score (a day left early marked *Stopped*,
  not drawn as a low score), points and time. Progress shows the rating
  charts too; the Journal shows each
  day's quiz. A chart needs two days to draw a line. With fewer, a
  section draws no empty charts and says why once, under its heading:
  "Not enough yet" and when they start, for someone with fewer than two
  days of quizzes ever; or, for someone with more, that the range shown
  holds too few ("Only one day of quizzes in this range").

### Reports

A report is one `.practicekit` file sent by AirDrop, Messages, Mail or Files.

- **Share:** days (the last 7 days, opened on; since the last lesson,
  from its day, or with none the last 7 days; the last 30 days; custom,
  whole days), each as many dates as it names, today among them, from
  the start of the first (the last 30 days on Dec 11 are Nov 12 to Dec
  11), counted back from today, never from the first day of a week,
  which the Mac's Language & Region settings choose, so the choice
  means the same days to the person and to whoever reads the report. A
  line under the choices, set in under them as their caption, names
  the days chosen, the count in parentheses, apart from a year's comma:
  "Dec 5 to today (7 days)"; "Dec 8, your last lesson, to today (4
  days)", or "No lesson marked yet, so Dec 5 to today (7 days). To mark
  one, choose its day in the Journal, then Mark as Lesson Day."; "Dec
  28, 2025 to Jan 2 (6 days)", the year added to a day in another;
  VoiceOver hears it as it changes, as it sits apart from the choice
  moved to; include
  journal and metrics, notes (any day can be left out, each listed with
  the start of what it says, not by date alone), recordings of the
  person playing, in a group of their own (*Recordings to share*), as
  under the notes they read as part of them. Songs go by identity, name and section only, never their audio;
  the sheet says so as "the songs' own audio is never sent", beside the
  person's recordings, which go along when they choose. Days with no
  session and no recording make no report: the sheet says there's
  nothing to share, and Save and Share are off. When the days can't be
  read, the sheet says "Which days have notes couldn't be read from
  your practice history, so the report can't be made yet." with *Try
  Again*, and Save and Share are off: nothing is shared before the
  person can choose which days' notes to keep private. While the days
  are being read, a frame's work, Save and Share stay on. A Save or
  Share that fails says so of that attempt alone, cleared as the next
  one starts: "The report could not be saved. Choose another place and
  try again." for Save, "The report could not be made. Try again." for
  Share. Days whose only
  recordings are left out make none either: the sheet says "There's
  no practice in these days, only your recordings. Select “Include my
  recordings” above to share them.", and Save and Share are off until
  the person includes them. The recordings offered are the ones sent,
  listed as the days are read, and copied away from the main thread as
  the report is saved or shared, the sheet saying "Saving…" or
  "Preparing…" beside its buttons, dimmed meanwhile. The sheet makes
  the report of whoever was practicing as it opened, until it closes: a
  switch made meanwhile in another window leaves it theirs.
- **Review** (a teacher or friend opens it): the person's week, comments on a
  day or a moment (a session has a field of its own only on a day of
  several, so a day of one asks once), a comment on all these days, which
  a report with no session needs most (its field opens from *Comment on
  All These Days…*, as a field on the page would take the keyboard as
  the window opens), suggested goals, progress marks (for example
  *Able to play → Mastered*), *Send reply…*. A comment takes as many
  lines as it needs: Return starts a new one, and ⌘Return sends the
  reply (*File › Send Reply…*), never Return, which would send a reply
  half written; a field would end the comment at Return and select it
  all, so the next key replaced it. Nothing they open changes their
  own journal. A report already open for review, opened again from
  another file of it (a copy sent twice), brings its window forward
  with what is written there: a second window would keep its reply
  over the first's. Each reviewer's reply is their own: the window shows the
  reply of whoever is chosen in the person menu, saying whose under
  the practice's title ("Replying as Ava"), where writing starts, and
  beside *Send reply…* ("This is Ava's reply. Each person who replies
  writes their own; choosing someone else in the main window's person
  menu shows theirs and keeps this one.", or, with the people who
  practice there unreadable, "…couldn't be read. Try Again in the main
  window's message reads them."), and choosing someone else shows
  theirs, blank if they haven't replied, VoiceOver hearing "Showing
  Ms. Lee's reply. Ava's is kept.", the one before kept as closing the
  window would keep it, and gone on with as written, even what couldn't
  be kept, when they're chosen again, so nothing is ever sent under
  another reviewer's name and the person who sent the report sees each
  reviewer's comments under that reviewer's. A report opened again goes
  on from the reviewer's reply last sent to it, each item under the
  identity it was sent with, so a reply
  sent again is taken in once, and from what was written since, sent
  or not: the reply is kept half a second after each change, as a Mac
  app keeps a draft, so closing the window or quitting asks nothing
  and loses nothing. Closing asks first ("Close without keeping your
  reply?", *Cancel* (Return) and *Close Anyway*) only when this Mac
  couldn't keep it, or won't, a newer PracticeKit's copy of it being in
  the way, saying what would be lost, as Quit does; Quit asks
  about it again, and tries it again, unless the report has opened in
  another window since, whose reply went on from what was kept and is
  the newer. A send never replaces a copy this Mac couldn't read: that one is kept beside
  it, its name dated (`<report>.2026-12-14 195812.json`). What goes wrong with this Mac's copy of
  it is said above *Send Reply…*, as a caution comes before what it's
  about, naming the copy and saying the reply sent isn't affected, as
  a teacher reads "the reply" as the one the student has. When the
  copy can't be read, the window says "This Mac couldn't read its copy
  of the reply you sent Sam before. The reply Sam has isn't affected,
  but comments you send again may show up twice for Sam." with *Try
  Again*, which goes on from it once it reads, keeping what was written
  meanwhile. The notice beside *Try Again* adds "Check that your
  library's folder opens in Finder (Settings › Library › Show in
  Finder). If it's on an external drive, check that the drive is
  connected. Then click Try Again." whenever a copy couldn't be read, as
  a library out of reach is the likeliest cause. A
  damaged one, no reply at all, is set aside beside it, as
  `<report>.damaged.json`, so the reply sent next never replaces it;
  the window says "This Mac's copy of
  the reply you sent Sam before is damaged. …The damaged copy is kept,
  set aside." with *Show in Finder*. One a newer PracticeKit kept is
  left as it is and never kept over, for that version to go on from:
  "This Mac's copy of the reply you sent Sam before was kept by a newer
  PracticeKit, so it can't be changed here. … Update PracticeKit to go
  on from it." with *Check for Updates…*. Neither has *Try Again*,
  which can't help; when a reply sent can't be kept, it says "Your
  reply was sent, but this Mac couldn't keep its copy to go on from
  when you open Sam's report again." with *Try Again*, which keeps the
  reply as sent; and when the reply as written can't be kept, "This Mac
  couldn't keep your reply to Sam as you wrote it, to go on from when
  you open Sam's report again.", whose *Try Again* is the one beside
  the copy's when that has one. The reply as written before is never
  lost without a word either: one this Mac can't read is left as it is
  and said ("This Mac couldn't read its copy of the reply you may have
  been writing to Sam. If there is one, it's kept beside what you write
  here.") with *Try Again*, which goes on from it while nothing has
  been written since, and it's set aside, dated, once something
  written here is kept; a damaged one is said where it was
  set aside, with *Show in Finder*; and one a newer PracticeKit kept is
  left as it is and never kept over, saying what's written here can't
  be kept, with *Check for Updates…*. Each session's heading says "22 of
  30 minutes", and each session says its song's full speed and how it felt
  ("Basket Case (full speed 92 BPM), felt OK"), and each step what a
  teacher judges readiness to move up by: its reps in the order played,
  each run of clean or missed reps by their tempos (three or more alike
  in a row as "65 ×4"), ending on its result, the tempo the person's
  clean runs in a row held, at the slowest of them, or else its best
  run: "Cold run clean at 60 BPM · clean at 61, 62 BPM · miss at 63 BPM
  · clean at 64, 65 ×4 BPM · held 5 in a row at 64" ("best 4 in a row at
  65" short of it), since listed all clean then all missed they read as
  a climb that wasn't; a cold run slower than the tempo last held for clean runs
  in a row before it says that tempo ("Cold run clean at 64 BPM (last held
  70)"), as a clean one under it would read as a success, and one played
  with Key moved says how far ("Cold run clean at 60 BPM, a half step
  up"), as it isn't the song in the band's key. Under its steps, each
  time the coach offered help and what was tried, as the journal says
  it ("Help: Three misses in a row. Tried: Slow down 10 BPM."), since
  what got in the way is what a teacher works on next. Each take is heard under its session (the one on its song
  that ran when it was recorded, from its start to its end, so a take in
  a sitting past midnight is heard under it and one after a session
  ended stands on its own), as "Take, 3:41 PM", with the speed and Key
  the song played at as it was recorded ("Take, 3:41 PM at 75%, with
  Key a whole step up"), so a take in another key than the recording
  isn't marked as wrong notes; a take no session
  claims is listed under *Recordings*. One take plays at a time, its
  button saying Stop and *Comment on This Moment* beside it while it
  plays, and Play again once it is stopped or plays to its end. A take
  that won't play says why under it, and what to do: its sound couldn't
  be read ("This take's sound couldn't be read. If the report is still
  copying or downloading (Show Report in Finder shows it), wait for it
  to finish, then click Try Again. Otherwise, ask Sam to send the
  report again.", "the person who sent it" for a report naming no
  one), with *Show Report in Finder* and *Try Again*, plain buttons,
  as a take scrolled out of sight would otherwise be tried again unseen
  by Return;
  VoiceOver hears it each time Play or Try Again fails; or the Mac's
  sound output didn't start ("Your Mac
  couldn't play sound. In Sound settings, choose your speakers or
  headphones, then press Play again.", beside Open Sound Settings,
  VoiceOver hearing it as it appears). At the top, under the days and
  the counts of sessions and lessons, the days at a glance, a line each,
  any with nothing to say left out: "Practiced on 4 days: 95 of 120
  minutes" (the seconds added before rounding), "Cold runs clean: 3 of 5",
  each chord change's first minute timed, its best, by which the drill
  tracks it, and its last ("Chord changes in a minute, G→C: first 18,
  best 22, last 19"), and how the sessions felt, hardest first ("Felt: 1
  too hard, 3 about right"), so a teacher sees the stretch before its
  days. A report keeps the person's time zone, and its days, dates and
  times are theirs, so a reviewer elsewhere reads the days they
  practiced on, each session on the day it began where it began, as the
  journal counts it. Then *Tempo
  Held for 5 Clean in a Row, Each Day* gives each song's tempo held for
  the person's clean runs in a row of the whole song on each day it held
  one, at the slowest of them, as Progress charts it (one lucky run would
  overstate it), dated, with its share of full speed when the song's is
  known, a share below it never rounded up to 100% and one at or past it
  said as full speed ("Basket Case (full speed 92 BPM): 64 BPM on Dec 7
  (70%), 72 BPM on Dec 9 (78%)"), to see at a glance whether it is coming
  up.
  *Suggest a Goal…* opens the goal's fields, its own field taking the
  keys as it opens and *By*, a day today or later, a week out at first,
  last (first, it took the keys, and arrow keys moved the date), with the
  kinds Today's goals have, a number typed for one cleared for another:
  *In Words*, or a number to reach,
  *Tempo*, *Clean Streak* or *Minutes*, a tempo or streak on one of the
  songs the report practiced or one of its parts (the sections the
  report carries, as Today offers them), said as Today says it ("Basket
  Case, Chorus: 5 clean in a row at 90 BPM", the clean runs the
  person's own rule asks for), only that part's reps counting. A tempo
  is said beside what it is measured against: "Whole song: best held 84
  BPM, full speed 92 BPM". A goal suggested by mistake is taken back
  before sending by its Remove button, the Delete key once its row is
  clicked, or *Remove Goal* in its shortcut menu.
- **Reply:** comments go into the journal, one on all the report's days
  with those days, above them; each suggested goal and progress mark is
  accepted or declined by the person, a goal said with its date ("Ms. Lee
  suggests a goal by Dec 18: …"). A goal accepted is Today's goal of
  its kind, from the teacher, until its date, tracked and checked off as
  the person's own are; one on a song no longer in the person's
  library, or on a part its song no longer has, comes in words, checked
  off by hand. A reply comes in whole or not at all. A goal or mark
  names its song as the report did, by its identity, so of two songs
  that share a title (`Basket Case` and the person's own cover of it)
  it is the one the reviewer chose. A reply taken in again adds nothing, and so does the same
  reply sent twice (saved again with a word added, or after AirDrop
  failed): each comment and mark keeps the identity it had as it was
  first written, so the person never sees one twice. The latest send
  wins, by when the reviewer sent it: a comment edited since is changed
  in place, and a mark changed since replaces the one waiting, or,
  already answered, waits for an answer again; the reply is said as
  taken in, not "already taken in". What the reviewer took out since
  an earlier send goes, and is said as gone, apart from what came in.
  A reply that changes nothing says it was taken in before or replaced
  by a later reply. An earlier send opened after a later one changes
  nothing, so it never puts back an old comment or undoes an answer;
  and a mark is the same mark while it names the same song and status,
  even once the song's folder has moved. What a
  journal took in before sends were timed counts as sent before any
  reply, so the first reply opened after the update stands, even an
  earlier one: when a comment came in says only that its reply was sent
  by then, and a later reply may have been sent before that. A reply
  not added says so under "Couldn't Add the Reply", the file having
  opened, and names its reviewer: for a read that failed, with *Try
  Again*, saying the reply file is unchanged; refused by the practice
  history, that trying again won't help and nothing changed, with only
  *OK*; as its save closed the history, that the window's *Try Again*
  opens it, then the reply opens again.

### Settings

- **General:** the person practicing's own, kept with them in the
  journal (`PreferencesModel`), each unavailable while no journal is
  open to keep it in: with more than one person, the first section
  says whose ("For Sam") and its footer that each person has their own
  and how another's are changed ("Everyone has their own settings. To
  change someone else's, choose them in File › Who's Practicing.").
  Appearance (System, Light, Dark), the whole app's while they
  practice; *Open on the tuner*; step chime; break reminder; *Guitar input*, the input of the Mac's sound
  input the guitar is plugged into (an interface's Input 1 or Input 2,
  or *Stereo Pedal* for a stereo pedal or modeler in both, named for who
  it's for so a guitar and a microphone are never mixed, offered only
  for a device with more than one, read again as an interface is plugged
  in), which the tuner, the amp with its meter and looper, and takes
  use, its line saying so, and which the Tuner and Play's amp offer
  too, beside what they hear; then
  Online, the lookups of the person practicing (*Online lookups*); and
  last the Mac's own, whoever practices: *Check for updates
  automatically*, headed "Updates, for everyone on this Mac" with more
  than one person, where the rest are someone's.
- **Library and storage:** library folder (choose, show in Finder;
  choosing another takes Quit's two steps, as the other library's
  notice starts afresh: it tries a save that failed again first, then
  asks as Quit does, "If you choose another library now, the change is
  lost.", with *Try Again*, *Choose Anyway* and *Cancel*, and asks too
  about a session under way or a take being recorded ("Choose another
  library now?", "Your practice session ends here, saved as if you
  stopped it.", *Choose Library* and *Cancel*); then it ends and saves
  those, and asks again about a save of theirs that failed, without
  *Cancel*, as staying wouldn't bring them back, never again about what
  the person chose to lose already, as Quit asks in the same words. It
  waits for takes still being saved, ten seconds at most, as Quit does,
  and asks about one saving on past the wait ("A take is still being
  saved", "If you choose another library now and it can't be saved,
  you won't be told.", *Wait* and *Choose Anyway*); its row is written
  once it is saved, as the same practice history opens for the library
  chosen.
  Songs importing into the library left stop, and so does an export,
  once the mix in hand is made, as no sheet is left to show it, so the
  first question names them, the songs as Quit's does (Quit never meets
  an export, as its sheet refuses Quit while it works), with *Keep
  Importing* or *Keep Exporting* first ("If you choose another library
  now, Song One stops, and you'll need to import it again."), and says
  "Everything else is saved." when it is; an export already stopping
  isn't asked about, as it finishes the mix in hand either way); *Keep
  this Mac awake while importing*; space used by separated tracks (the
  stems), exported mixes and the instrument separator (the model), in
  those plain words and the primary color, nothing yet said "None yet",
  never "Zero kB", with a line saying what separated tracks are; a
  row per song to delete its tracks or mixes (*Delete Separated
  Tracks…*, never a bare "Delete Tracks…", which reads as deleting the
  song), or move the song to the Trash, with what each deletion means.
  The tracks go to the Trash, and the question says so, what emptying
  it frees, and that playing the song again means importing it from its
  original song file; mixes, which Export makes again, are deleted, and
  those made before the song was separated again, which it can't, go to
  the Trash, or, on a drive without one, are deleted for good: the
  question says them apart ("This frees 280 MB. Export can make the
  song's mixes again, but not the 8 in “Earlier mixes”, made from its
  tracks before you separated it again: they go to the Trash in
  Finder.", or "…: they're deleted for good, as this drive has no
  Trash."), and so does the footer. The
  rows are read again as the library changes, and a deletion reaches
  only the folder its row was read from: a song moved to the Trash
  since, another imported under its name, is left alone, said, and the
  rows read again. A row is the song's name, what
  its tracks and mixes take ("Tracks 140 MB, mixes 48 MB", in the
  primary color, as the gray of a label's second line fails the contrast
  audit), then its buttons on a line of their own, so every row's wrap
  alike. A library folder that can't be read is said first, under the
  folder, with the problem's icon ("PracticeKit can't read the library
  folder. If it's on an external drive, connect it, then click Try
  Again. Otherwise, click Show in Finder to check that it's there, or
  click Choose… to use another folder."), and *Try Again* beside *Show
  in Finder* and *Choose…*. Where the folder isn't there, the sentence
  says why as far as the Mac can tell (`LibraryLocation.whyNotThere`):
  its drive isn't connected ("The drive “Guitar”, which holds your
  library, isn't connected. Connect it, then click Try Again."), or it,
  or a folder on the way to it, is gone from the one that held it
  ("There's no “PracticeKit” folder in “Music” any more. If you moved
  or renamed it, click Choose… and choose it where it is now.", or,
  for a folder above it, "…which held your library. If you moved or
  renamed it, click Choose… and choose the “PracticeKit” folder inside
  it."). Show in Finder selects the folder in the one holding it, or,
  where it isn't there, opens the nearest folder above it that is, so
  it never shows nothing, nor a parent folder with nothing selected
  that looks as if the library were in it (`LibraryLocation.inFinder`);
  the sizes read
  "Unknown", and the songs, with what deleting does, aren't shown, as
  none was read, never as if they were gone. The model and the journal
  are never deleted here.
- **Moving a song to the Trash**: *Move to Trash…* in Settings ›
  Library, in the song's row menu in the sidebar, and *File › Move to
  Trash…* (⌘⌫) for the song the window shows, dimmed with none or while
  a text field types, as ⌘⌫ there deletes to the start of the line. All
  three ask alike, titled for the button: "Move “Harbor Road” to the
  Trash?", with *Move to Trash* and *Cancel*. It says, in three
  sentences, what goes to the Trash ("Its tracks, mixes and your 7
  recorded takes go to the Trash.", or with others' "10 recorded takes,
  3 of them by someone else who practices here,", "by other people" for
  two or more, never named; with nobody practicing, "4 recorded takes",
  nobody's in particular), that it can be put back from the Trash at the
  end of the sidebar or with Edit › Undo, and that emptying the Trash
  frees what it takes, counting all of it, and removes it for good,
  while the practice history stays ("everyone's practice history" where
  others practice here too). Its sections, chords, lyrics and tab placement are
  the history's, so they stay too. The folder goes to the Trash, then
  the history notes the song there, in one turn. A folder that can't be
  moved says to check that it opens in Finder, with *Try Again*, which
  asks again, and *Show in Finder*. A note that fails
  moves the folder back, and the window says "PracticeKit couldn't move
  Harbor Road to the Trash." with *Try Again*, which asks again, and
  reads the library again, as the song may have changed since its list
  was read; or, when the folder couldn't come back either, names it in
  the Trash, says to drag it into the Songs folder, and offers *Show in
  Finder*. A note whose failed save closed the history says the same on
  the history's screen, as the window closed with it; the next opening
  forgets it. *Edit › Undo Move to Trash* (⌘Z) in
  the window that moved it puts it back, and *Redo* moves it again; a
  Put Back offers *Undo Put Back*, which moves it to the Trash again,
  unasked, as Finder's does. A song moved or put back by any other
  command, here or in another window, ends what Undo and Redo offered
  of it, so neither is refused later. Before the folder goes, each
  window showing the song stops it, saves a take being recorded, and
  shows *Choose a Song*; a take saved later fails, said, rather than
  making the folder again. A library whose own folder holds tracks is
  never moved to the Trash.
- **Putting a song back**: the sidebar ends with a *Trash* section while
  the Trash holds a song moved there: each row its title, with no
  button, as Mac sidebars put none in rows; *Put Back* in its menu, and
  *Song › Put Back* (⌘⌫, in place of *Move to Trash…*, as Finder's File
  menu swaps them) while the row is chosen, which shows "“Harbor Road”
  Is in the Trash", "Moved to the Trash yesterday. Put it back to
  practice it again. Emptying the Trash removes it for good, with every
  take recorded along with it; its practice history stays." ("just now"
  within the minute), with *Put Back*. Put Back moves the folder back
  into the library's Songs folder, then the history notes it, in one
  turn, and opens the song once the library read again lists it, the
  Trash's screen showing till then; a
  note the
  history refuses, carrying on, leaves the folder back, and the library
  read again finds the song ready. It moves
  nothing over a folder back already ("“Harbor Road” is in your library
  already."), asks for a drive that isn't connected ("Connect the drive
  “Gig Drive” to put “Harbor Road” back.", with *Try Again*), offers
  *Try Again* and *Show in Finder* when the folder couldn't be moved,
  and says when the Trash no longer holds it. A song emptied from the Trash is listed nowhere: its
  practice history stays, still under its title, and importing its file
  again starts a new song. A folder dragged back from the Trash into the
  Songs folder by hand is listed again at the next read.
- **People:** profiles and roles.
- **Advanced:** *Pitch of A*, its row *Tune to*: the pitch of A above
  middle C, A4 (440 Hz unless changed), which the tuner, the app's own
  notes (Learn's and the Quiz's notes and chords, the chord step's
  strums, the scale step's sounds and Play's drone, which is held, not
  plucked) and songs with Match Your Tuner on follow. Exported mixes are
  tuned to A = 440 Hz, for other players. Its line, three at most, says
  so, and that most music today is tuned to A = 440 Hz. It is the person
  practicing's, kept with their preferences, named in the section's
  header with someone else to choose ("Pitch of A, for Sam"), and its
  footer says how another's is changed, as General's does: each of
  them reads it as it sounds or tunes, so the tuner open as someone else
  is chosen tunes to theirs at once, and the one the app opens on to
  the pitch the person chosen last set.
- Every tab is the same size, as in System Settings; a longer pane scrolls.

### About

The app name, version, © 2026 Jacob Delgado, the MIT License, the practice
method credit, and every bundled or downloaded component `NOTICE` lists,
with its license and, for LAME, its copyright, as LAME's license asks.
`App/Resources/Credits.html` is written by hand from `NOTICE`, which lists
one component to a line, `- <name> <version>`, `- <name> (<note>)` or both.
`just build-release` fails when the credits leave out a name so listed,
or when `NOTICE` has a bulleted line of another shape, which might hide
one (`scripts/check-release-app.sh`).

**Help › Acknowledgments**, last in Help after a line and not in the
Window menu, opens a window of its own: each component `NOTICE` lists,
in a sidebar, and beside the one chosen its source, its license as an
SPDX expression, what `NOTICE` says of it, and each of its licenses in
full. They are read from the app's own `Licenses` folder, which
`just build-release` checks, so the window shows the texts that ship.
The list has the keys as the window opens. The texts are a read-only
text view: Tab reaches it, Page Up and Page Down page through it, Edit ›
Find › Find… (⌘F) searches it, and Find Next (⌘G) and Find Previous
(⇧⌘G) step through what it found. The credits
point there instead of naming each license. A copy missing its texts
says so, with Download PracticeKit and Read on GitHub, which opens that
version's `NOTICE`.

## The method

All numbers here are data the coach reads, so a teacher's reply or a future
setting can change them. None are hard-coded in views.

| Rule | Default |
| --- | --- |
| Clean in a row to pass | 5; a miss resets |
| Rest between tries | 10–20 seconds |
| Tempo up | after 5 clean in a row on 2 separate days: on a song, +5% of its full speed (5 BPM at 100, 9 at 184, at least 1); to the click, +5 BPM |
| Ready to play | at full speed, 5 clean in a row; then, on 2 later days, a clean cold run of the whole song at full speed with the guitar off; a missed one resets |
| Tempo down when it falls apart | on a song, −10% of its full speed (10 BPM at 100, 18 at 184, at least 1); to the click, −10 BPM |
| Break | 5 minutes after about 25 minutes, off the guitar and phone |
| Short session | 5 minutes, what was chosen, still a practice day |
| Lesson day | a full practice day, for the streak, the week and the block |
| Streak rule | one day off a week is fine; a second within seven days ends it; it runs to today, or to a day kept after it (a session begun where it was already tomorrow, before a flight west over the date line) |
| Weekly target | 5 practice days |
| Block | 12 weeks |
| Scale gate | 80 BPM one per click; 60 BPM two per click; eyes-closed run |
| Scale from memory | once on the 1st, 3rd, 7th and 21st day after a scale passes, each due until the next one's day (the last for its day), then in the weekly review; a miss, again 2 days later; 2 misses in a row put it back on the path, its first part (one note per click at 80 BPM) to pass again |
| Struggling: misses | 3 in a row |
| Struggling: no progress | 5 practice days |
| Flash cards | 3 Leitner boxes: 1, 3, 7 days |

Plans by length. Only what was chosen is in a plan (warm-up, scale, song,
chord changes), with the method's own steps around it: tuning, and with a
song, hearing it first, a review and eyes closed. Tuning takes none of
the minutes chosen: it readies the guitar for practice, so its time is on
top of them and left out of the time practiced, and it isn't timed (no
countdown, chime or pace). Every other step gets at least a minute; the
rest is shared by these weights and rounded so the total is exact, a spare
minute going first to the song, then scale, chord changes, warm-up. With
more steps than minutes, the method's steps go first (hear it, eyes
closed, review); a chosen item never does, nor a song's *Cold run*, nor
tuning, which takes no minute. A song played in an
earlier sitting today is in the ear already, so a later sitting's plan
doesn't hear it first. A guitar tuned with the tuner the app opens on
(finished with *I'm in tune*, not skipped) is in tune already, so a plan
made within the hour after, in any window, doesn't tune it again, for the
person who tuned it: someone else chosen may not play the same guitar, and
a skipped *Tune* costs a session out of tune where an extra one costs a
minute; strings
drift as they warm and are played, so a plan made later does. A plan left
showing as the hour passes is suggested again, opening by tuning, unless
the person edited it: their edits stay, and *Tune* is theirs to add. That
holds for the app's run and isn't saved.
The chord changes come before the song, so the song plays changes the hands
have just drilled. Drilling the song's own changes would warm up its cold
run, though, inflating the measure of what stuck (and *Ready to play*), so
with the day's cold run due the song's step is split around them: *Cold
run*, the song played once, then *Chord changes*, then *Song*, its reps.
The cold run takes a third of the song's minutes (rounded, at least one),
the reps the rest; every other step keeps the minutes it would have had.
Two chords chosen aren't the song's material, so they stay before the
song, which keeps its cold run; and once the cold run is played (a later
stretch, a later sitting) the changes come before the song in one step.
Edit Plan treats the two as any steps: with the *Cold run* removed, the
first song step played takes the cold run; moved after the song, it finds
the cold run played and says so.

The review plays a song once through, start to finish, so older work
stays alive: of the songs the person can play (*Able to Play* or *Fully
Learned*) other than today's, one that stopped in its last review first,
then the one reviewed longest ago. With none, it is a *Play-through* of
the song practiced most recently that isn't today's, which isn't learned
yet, so isn't a review; with no other song, of today's song. Practiced
recently means in the person's last 50 sessions, about two months of
daily practice. Only a run
through the whole of a learned song since it reached Able to Play or
Mastered counts as its review, for which comes first and for fading:
a play-through, a run over one part, and the reviews from before a
song was moved back to Working On and learned again don't. A passed
scale is never the review: the scale step brings passed scales back from
memory (*Scales*). Its reps count toward that song's goals.

The review's step fits its song: the plan gives it at least the song's
length at the tempo it is played (a review at full speed, a play-through
where it was left off), rounded up, and a minute to set it up. The extra
minutes come from the song's reps in the same stretch, so the steps keep
their order and the day its length; the reps keep at least half their
own, as they are the day's work. A stretch that can't spare the minutes
leaves the review as weighed, and it plays one part of its song instead,
from the bar before: the part its last run slipped in; or else the part
after the one it last played, so the parts take turns, the first after
the last; or else the first ("This step has time for one part of Harbor
Road: the Bridge, where it slipped last time. Play it once with the
band, its guitar off, at full speed (92 BPM), from the bar before.";
"…: the Chorus, after the Verse you played last time."; "…: the
Verse."), with one button to set it up: **Set Up the Bridge** loops it
at full speed with the song's guitar off; for a play-through, **Loop the
Bridge at 80 BPM** loops it where the song was left off. A miss then doesn't ask where it slipped. A song with no parts
marked plays whole, over its minutes.

| Length | Steps and weights |
| --- | --- |
| 5 min | Only what was chosen: song 3, scale 2, chord changes 2, warm-up 1 |
| 6–10 min | Tune (not timed), hear it first 1, warm-up 2, scale 3, chord changes 3, song 5, eyes closed 1 |
| 11–30 min | Tune (not timed), hear it first 1, warm-up 3, scale 3, chord changes 4, song 6, review 4, eyes closed 2 |
| Over 30 min | 5-minute breaks splitting practice into even stretches of up to 30 minutes (one break up to 60 minutes, two up to 90, and so on); tuning, hearing it and the warm-up open the first, eyes closed closes the last, so the session ends on the song; the song is in each, and so are the scale and chord changes, except that with a song a middle stretch gives their time to the song and the review, so the drills aren't repeated stretch after stretch; the review is in the middle stretches, or with none, in the last. A middle stretch's song step works on the part missed most today. As it starts, it counts the day's misses in each of the song's sections since the section last passed (five clean in a row over it, over a part holding it, or over the whole song): misses over the section, or over a loop inside it that no part of the person's inside it holds, as a miss counts to the innermost of their sections holding all of its run (*Songs › Player*), and in run throughs that slipped there, in today's sessions and this one so far. Sections of one name (the choruses) count theirs together, as the same music, and the step works on the one of them missed most; a tie goes to the first in the song, and the step says it was a tie. The step loops the part from a bar before it to a bar after as it finds it, the playhead at the loop's start, so its runs are the part's from the first and Play plays the part, wherever the song was left ("First run: play the Bridge once, from the bar before.", for a part with a whole bar before it, a part exactly a bar in too; "from the song's start" for one less than a bar in, whose loop starts at the song's start; "from the start" only for a part at 0:00, which has nothing before it; the review's one part and its loop after a miss say the same, and so does each loop button's help), with a *Loop* button to loop it so again; its tile says "the part missed most today", and the step names the part and its misses, a miss being what a run is, never "missed", and VoiceOver hears that line as the journal's read brings it. A pass needs its clean runs in a row, one after another over the part, over a section or loop holding it, or over the whole song; a clean run of a loop inside the part isn't the part, and passes nothing. A miss over the whole song says no part, so with none in a part the step plays the whole song and says the runs don't show where, never "no misses", which reads as praise unearned right after a miss ("Today's runs don't show which part slipped: choose the part that gave you trouble, or play the whole song."), or before the day's cold run, which comes first, as a part chosen before it would make it the part's, "After the cold run, choose the part that gave you trouble, or play the whole song."; with no sections it says how to mark one, and once one is marked offers *Choose Part…*. *Choose Part…* in the step and the Session menu, each part's start and misses beside it as read again when it opens ("Chorus 2 (1:52): 1 miss today"), works on another part, looped, or the whole song, unlooped, for the rest of the step: its runs so far and a pass stay, and the count toward one starts again. A day planned on one part keeps that part. The last stretch gives the scale and the song other jobs. Its scale step is *from memory, then phrases*: the scale the first stretch worked on, played once up and down with the neck hidden, then a minute of short phrases over a drone, each ending on home. The run from memory is the session's rep alone, never the scale's gate or its review, so a miss there can't send an unpassed scale back, and the scale isn't chosen again in it; the phrases after it are free play, counting nothing, as the review's minute is. Its song step is *Put it back together*: the whole song played through, start to finish, after the day's work on it and its parts, so the day ends on the whole song before eyes closed |
| Over 90 min | Two sittings: the plan is the first, the longer half; coming back, the second plans the other. *One Sitting* opts out, with a 20-minute break nearest an hour in |

## Data model

Stored with SwiftData in the library folder, in one schema with no
migrations before 1.0: docs/data-model.md says why each model exists,
how its shape changes before and after 1.0, and links to
the listing of its shape. The model is shaped so iCloud
sync can be added after Developer ID signing (#14): every property optional
or defaulted, no unique constraints, every relationship optional, and a UUID
on every record. Sessions and events carry a client-generated ID so a record
sent twice (a report imported twice) is stored once.

**Facts are recorded; totals are computed.** The journal stores what
happened (a rep, a tempo change, a rating) as events. Streaks, bests,
verdicts and charts are derived from them, never stored as the truth.

| Entity | Holds | Belongs to |
| --- | --- | --- |
| `Person` | name, role (student or teacher), avatar color | |
| `Song` | its `SongID`, the name of its folder, by which the journal's `SongRecord` names it; and, kept in that folder, its title, artist, key, tempo and whether the person confirmed or corrected it, tuning offset and cover art | the library (shared) |
| `Section` | name, start, end, confirmed or suggested; changed in place, so history names it as it is now, and retired, never deleted, once removed while history or someone's rig names it | `Song` |
| `SongProgress` | status (want/working/able/mastered), status dates (its last change, when it first reached Can play, and when it last came into Can play from outside it, which its reviews count from: a song moved back to Working On and learned again starts over; moved within Can play, it keeps that date). One per person and song | `Person`, `Song` |
| `Rig` | slot, name, blocks and their settings, cabinet, mic | `Person` |
| `SongSetup` | how the person set the song up in the player: speed, Key, tuning corrected or not, the song's click and its level, each track's fader strip, the shape they play each chord in, the rig each section plays with and how the rigs change (by section or with the pedal), and the part of the tab they show. One per person and song, made by their first change | `Person`, `Song` |
| `PedalMapping` | device, input (left, right, both, long press), action | `Person` |
| `Session` | planned minutes (its timed steps', so not Tune's), started, ended and how (finished, stopped early, or interrupted: app or window closed, person removed), paused time, time tuning, plan template, rating, note; its practiced time is its time less its pauses and its tuning, as tuning isn't practice (a session that only tuned practiced none, and makes no practice day: not on the Journal, in the streak or the week's marks, the blocks or a report's days), the one figure the day's minutes, the streak, the Journal, Progress, Session Saved and reports count | `Person` |
| `Step` | the step of the method (its kind follows), planned minutes, actual start and end, time taken without pauses, what it worked on (a part, a scale, a chord change, a warm-up exercise, a review's song); its words ("F major, position 3") are composed as it is read | `Session` |
| `PlayTime` | song or rig, minutes, counted as practice or not, revisit flag | `Person` |
| `Rep` | clean or miss, cold run flag, tempo, timestamp; played with the guitar part silent and drums, bass and vocals all heard, each at 25% or more on its fader (off for playing along, muted, its fader all the way down, or the other three soloed; only the drums soloed isn't one) or heard; how far Key moved the song from its recorded key, in semitones, up when positive (a run a half step up isn't the song in the band's key; none means the band's key, as recorded or moved just for the song's tuning on the person's guitar); what a rep of a step on the session's song covered: the whole song, a section (named as it is now), a plain loop, or the click alone; the loop a rep over a section or a plain loop was played over (its start and end in seconds of the song, and how far an edge can move and still be that loop, a bar), as a section's edges can move later and a plain loop has no other record of where it was; and whether it was a run once more after a review's run through | `Step` or `PlayTime` |
| `RunThrough` | a review step's first rep, its run through: a review of a learned song, or a play-through of one not learned yet; the whole song, or one part (named as it is now); the song's full speed then; and for a run that wasn't clean, whether it kept going or stopped and the section it slipped in, once said. Kept as soon as the run is marked, and again as each question is answered | `Rep` |
| `ChordDrill` | chord pair, shapes, clean changes in one minute | `Step` |
| `ScaleProgress` | scale, position, each pass of a gate part with its date, passed date; its runs from memory | `Person` |
| `ScaleColdRun` | a passed scale played once from memory: when, and clean or missed; a check, or a review's first run; for the miss that slipped, the part it put back to pass again, so the Journal's block counts that part unpassed until it passes again | `ScaleProgress` |
| `WarmUpProgress` | exercise, finger order, even at 60 BPM date | `Person` |
| `Goal` | kind (tempo, streak, time/items, free text), target, the song, part, scale or chord change it is for, source (person, teacher, suggested), day, done, and for a teacher's goal the day it is due by, running from its day until then; a teacher's suggestion waiting to be accepted keeps its kind, target and song beside it | `Person` |
| `Lesson` | date, teacher, rating, notes | `Person` |
| `Note` | day, what broke, what fixed it, how it felt, tags (relaxed, sore, tense, recorded) | `Person` |
| `HelpTaken` | the coach's suggestion taken, by its id in the coach's catalog, and for slowing down its amount; with `HelpShown`, the help's reason (misses, stuck, tense) | `Session` |
| `Card` | deck, prompt, answer, sound, generated from | the app (shared) |
| `CardReview` | box after the last answer, and every answer: when, right or wrong | `Person`, `Card` |
| `TheoryLessonDone` | lesson, when the person marked it done | `Person` |
| `Comment` | author, target (day, song moment, session, or a report's days as a whole, kept with those days), text, from a report; it and a suggestion each keep when the reply they last came in was sent, and an item a later reply took out is kept as taken back (`TakenBackReplyItem`), so an earlier send changes neither | `Person` |
| `TakeRecord` | a take: where in the song it starts, the speed and pitch it was recorded at (Key, and Match Your Tuner's pull), when it was recorded (as it stopped), and whether it plays along; its sound a file beside its song in the folder of the person who recorded it (`takes/<their ID>/`, ARCHITECTURE.md), written before the row and deleted before it; deleted with them | `Person`, `Song` |

Each person's own settings are in the journal, with them
(data-model.md): their preferences (`PersonPreferences`), which are
everything in Settings › General but the update check, the pitch of A,
the song's volume, the loop's lead-in and rest, whether the looper and
the journal's block key are open, knobs as sliders, and Theory's Keys
or Modes; the sound devices they chose (`SoundDeviceRecord`); their
four rigs (`SavedRig`); their pedals (`PedalAssignment`); and a long
day's second sitting waiting (on `Person`). Someone else chosen finds
theirs, a removal takes them, and no report carries them, as none is a
fact of practice. Settings that are this Mac's, whoever practices (the
library's folder, who practiced last, an import's keeping the Mac
awake and notifying, asking about online lookups, the Settings pane
last shown, the Trash shown, windows' state), live in `UserDefaults`
(`AppSettings`), and only those: a lint rule keeps `@AppStorage` to
`AppSettings`' keys.

PracticeKit has no backup and no restore before 1.0: the journal's
shape still changes, and a backup's format would change with it.

## Report file

A `.practicekit` file is a folder package: `report.json` (a version number,
the person, the day their practice history began (the day they were
added, or the report's first session's day if earlier, as a session's
day is where it began, at its start where they live), the date range, the records above
for that range, each with its
UUID, the person's time zone, which names its days, each session's day,
the day it began where it began, at its start in that time zone, each
session's end, which holds the takes recorded while it ran, each
session's song, by identity, name, artist and length, and that song's confirmed
sections, by identity and name) and
`recordings/`, each take with the speed and Key it was recorded at. A reply is the same format holding `Comment`
(on a session, a day, or with neither, all the report's days), `Goal`
(source teacher; in words, or a tempo or clean streak on a song, by
its identity and name, or one of its sections, or minutes) and status suggestions that point at the original
UUIDs. Each comment, goal and mark keeps one UUID however often the
reply is sent, as the reviewer's library keeps each report's reply once
sent; a later send also lists by UUID what it took out since (a comment
cleared, a goal removed, a mark put back). Importing is idempotent: a
record already present is skipped, though what an older version kept
without, a comment's days or a goal's number, is added to it. The
latest send wins: its edits replace an earlier send's, what it took out
goes unless the person already answered it, and an earlier reply opened
again changes nothing. The format's version is 3, raised when a field
changes meaning or becomes required. Version 3 is the first written
after the fresh start, so every field is required but one whose
absence says something (a step with no tempo, a session not rated),
and a file without one is refused as damaged. Opening a file reads its version
and kind before the rest. A file a newer version made, of any kind, is
refused before the rest is read: "This report is from a newer version
of PracticeKit. Check for updates, then open it again.", with *Check
for Updates…* (Return) where the app has it. A file older than
version 3, which named songs by title alone, is refused, saying what
is lost and what to ask for. A report: "This report was made by an
earlier PracticeKit, which this one can't read, and the practice in it
can't be shared again. Ask Sam to update PracticeKit and share a new
report: it holds what Sam practices from the update on.", as updating
starts Sam's practice history afresh. A reply: "This reply from Ms.
Lee was made by an earlier PracticeKit, which this one can't read, so
none of its comments, goals or marks are here. Ask Ms. Lee to update
PracticeKit, then share a new report for them to reply to, and ask for
anything from this reply you still need." A file naming no one says
"the person who sent it" or "the person who wrote it". Within a version, a field added since
a report was made reads as absent.

The review names a song by its title, and where another song the
report names shares that title, whatever the case, by who it's by too
("Basket Case by Green Day", "Basket Case by Sam"), and by its length
where that's another's of the title as well, or it's by no one
("Wonderwall by Oasis (4:18)", "Basket Case (3:10)"): in each session's
heading, the tempo lines, the goal chooser, the progress marks, the
takes, and a goal's words sent back, which Today shows. Songs of one
title are listed by artist, one by no one first. Where the
days a report covers start before the person's history began, as for
someone added after an update started a new one, the review's header
says "Sam's practice history began on Dec 3, 2026, so the days before
it show no practice.", and Share Practice Report says "Your practice
history began on Dec 3, 2026, so the days before it have nothing to
share.", so empty days don't read as days not practiced.

## Audio engine additions

Each item below is planned work. None of it exists yet.

- **Live input** from an audio interface with low-latency monitoring, the
  input meter and guitar volume. Shares groundwork with recording (#5).
- **Rig chain** from Apple's built-in audio units (gate and dynamics,
  distortion, EQ, delay, reverb), with the amp and cabinet built from them.
  Later, behind the same block interface: cabinet impulse responses (each IR
  pack's license checked), Neural Amp Modeler captures, and the person's own
  Audio Unit plug-ins. Product names are descriptive ("British 4x12"), never
  brand names.
- **Tuner:** pitch detection on the live input.
- **Metronome:** sample-accurate clicks scheduled in the render path, with
  emphasis, subdivision, gaps and the trainer; it can follow a beat grid.
- **Beat grid** (issue #2): beat and downbeat times found once per song, with
  corrections (half/double tempo, downbeat shift, offset). Candidate: the Beat
  This! model, converted like Demucs; its weights license must be checked.
- **Section suggestions:** repeated-part detection from the audio's
  self-similarity, marked unconfirmed until the person confirms.
- **Sound for Learn:** notes and chords for the circle, fretboard and cards.

## Colors

- Accent: light `#2B66A8`, dark `#7AAEEB`.
- How hard it felt: never red or green, as hard isn't bad. The rating
  is a segmented control in the system's colors; the journal shows each
  rating with a gauge, its needle low for too easy and high for too
  hard, in the text's color. Charted on the blue ramp, darker for harder (too hard, about
  right, too easy): light `#1D4677`, `#4A7FBF`, `#86AFDD`; dark
  `#3B70B3`, `#6A9FD9`, `#A9CBEF`, each step at least 15 apart in OKLab
  (×100) from the next.
- Sequential (heatmap, boxes): one blue ramp, light to dark.
- Single-series charts use the accent; text never takes a series color.
- Avatars: a person's initial on a circle of their system color, in black
  or white, whichever reads better on that color as drawn (light or dark,
  more contrast or not), so always at least 4.5:1. On each of the six
  system colors that is black, in light and dark alike, at standard
  contrast; Increase Contrast darkens some colors (blue, purple, pink and
  orange, in light), whose initial can then come out white.

## Open questions

- **Teacher privacy:** with no profile lock, anyone on the Mac can open the
  Teacher profile. A passcode on the Teacher profile alone may be needed.
- **Dual Stomp Lite:** whether its footswitches send anything a Mac can
  detect. The Pedal tab's Learn button tests it.
- **Licenses to check** before adopting: Beat This! weights, any cabinet IR
  pack, any amp capture.
- **Card set:** the generated decks (about 300 cards in 11 sets) need a list
  reviewed before they ship.

## Build order

1. Journal store (SwiftData model above) and people.
2. Today, the session flow and its coach, rating, the journal (collapsible
   days, calendar, 12-week block).
3. Songs: groups, status, revisits, time entries; player additions (section
   suggestions, passage selection, metronome).
4. Import screen and queue; Settings with storage.
5. Theory and cards with sound.
6. Progress.
7. Live input, tuner, rig and Play; pedals.
8. Reports.
