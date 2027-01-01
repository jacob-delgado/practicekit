# App (`App/`)

The SwiftUI app target: scenes, views, view models, and the UI tests. The root
`CLAUDE.md` still applies; this adds what holds here alone. The app is thin:
anything that can be tested without a window belongs in
`Packages/PracticeKit`, injected into views, never done inside one.

## Structure

- `App/Sources/` holds the app: one file per view or view model, grouped by
  feature in subfolders (`Player/`, `Library/`, `Import/`) once a feature has
  more than a couple of files.
- `App/UITests/` holds the XCUITest suite and its shared helpers
  (`FixtureLibrary.swift`, `UITestCase.swift`, `Waits.swift`,
  `EditMenu.swift`, `MenuBar.swift`), the accessibility audit, its
  filter and the filter's tests in `Audit/` (`AccessibilityAudit.swift`,
  with the window's display, picture and placement beside it), and the
  steps several suites of a feature share beside them (`SessionSteps.swift`,
  `Session/ReviewSteps.swift`, `People/PeopleUITestSupport.swift`,
  `Learn/LearnSteps.swift`, `Player/Tempo/SongTempoSteps.swift`,
  `Import/ImportSteps.swift`, `Library/TrashSteps.swift`,
  `Reports/ReportSteps.swift`).
- `Sources`, `Resources` and `UITests` are synchronized folders of the
  committed Xcode project: Xcode and `xcodebuild` build a file added to
  one, and leave out one deleted, with no change to the project. A
  Markdown file in one, a `CLAUDE.md` too, stays out of the bundle
  (`.claude/rules/build-tooling.md`). Change the project itself as the
  root `CLAUDE.md` says (*Working through Xcode*).

## SwiftUI

- **Observation**: models are `@Observable` classes owned with `@State` at the
  scene or feature root and passed down; no `ObservableObject` or
  `@Published` in new code.
- **Events are counted, not inferred.** `Observations` yields the latest
  value, coalescing what changed before its task looked and skipping a value
  set again, so a model following another never infers an event it must not
  miss from a change of value: the model that makes the event counts it, as
  `PlayModel.stops` does for the looper's model to say what a stop left out.
  What must happen before the next event isn't an observer's to do: the
  looper drops an armed or recording layer on every rig stop, before the
  engine can run again, as `RigPlayer.stop()` tells the looper's render side
  directly.
- **Views stay declarative.** A `body` builds views; side effects go in
  `.task` or in actions that call into the model. A view never does file I/O,
  audio work or parsing.
- **A value that changes many times a second is read only by the view
  that shows it.** The play position moves about thirty times a second
  while a song plays, a beat light's beat a few times, and the mix as
  a fader is dragged: a body that reads one, or a value computed from
  one, is built again as often, and so is each child whose inputs
  changed, or that takes a closure (below). Read it in a small view of
  its own: the bar's `PlayedStrip`, the guides' `ChordsNow`,
  `TabBarNow` and `NotesNow`, the waveform's playhead, which reads the
  position alone while the shapes under it are drawn once; zoomed in,
  the song scrolls, and all of it is drawn each frame in a
  `TimelineView`. A view split out keeps the accessibility modifiers
  for what it shows; a grouping or a hiding stays where it was.
  - A value shown at a coarser grain, the clock's seconds, the section
    playing or the lyrics' line, is stored and set only as it changes
    (`SongPlace`). A whole new value assigned to an `@Observable`
    property of an `Equatable` type tells no view when it equals the
    old; a change made in place (`value.field = …`, `append`)
    always tells, equal or not.
  - A view showing one part of a value reads that part alone, stored
    apart (`MixerStrips`: a strip a stem). A control bound to a whole
    struct is updated whenever any of its fields changes, so a control
    beside a fader holds only its own field and builds its binding
    inside (`MixerInspector`'s Mute, Solo and Speaker).
  - A child view taking a closure is built again with every body of
    its parent: SwiftUI can't tell two closures equal. Keep one off a
    parent that changes often, or make the child `Equatable` over what
    it shows.
  - An `onChange` that follows one goes in a modifier of its own
    (`FollowsSectionRigs`).
  - A `TimelineView` costs the window's whole display cycle, at nearly
    any rate, however little it holds: 2 ms of main thread a frame in
    the player's window, and it keeps the cycle running between its
    ticks. Move what moves with a value the app already sets at the
    rate it needs (the playhead reads the position, set about thirty
    times a second), and keep a `TimelineView(.animation)` for what
    must follow the display, as the zoomed waveform scrolling. Draw a
    moving mark as a shape moved by `.offset`, never a `Canvas` drawn
    again, and measure WindowServer's CPU with the app's.

  A unit test can hold a stored value to telling only as it changes
  (`SongPlaceTests`); none sees a view's dependencies, so
  `PlaybackRedrawUITests` counts the bodies of the window, the player
  and the bar, and the waveform's peaks drawn, while a song plays
  (`UITestBodyRuns`): a read anywhere else isn't counted. With a song
  playing the window took a whole core, and a fader dragged most of
  one, until they were kept so (#575).
- **Main actor by default.** Views and view models are `@MainActor`; long
  work runs in the package's async APIs, never blocking the main thread.
- **A screen's read is one value.** A model that shows many figures reads
  them into one struct that names whose they are and what they cover
  (`ProgressFigures`, `MonthRead`), and shows it in one assignment;
  views reach its fields through `@dynamicMemberLookup`. A failed read
  keeps the value shown. A picker or header shows what the value
  covers, never the choice still being read.
- **A model with a person's state is built for one person**, and its
  failures are theirs (`PersonProblems`). *Who's practicing* below
  says where it lives and how it takes part in a switch.
- **Previews** for every view; *Previews* below says what they cover.

## The journal

One journal for the whole app, held by `JournalHost` (`Sources/Store/`),
which `PracticeKitApp` makes once: open, unavailable for a
`JournalProblem`, or with nowhere to keep one (`JournalState`, in the
package's Journal module, where its transitions are tested).

- **A scene reaches the journal through the host,** never through
  `OpenLibrary`, which holds only the library's own parts. Its content
  is `WhileJournalOpen`: the scene on `OpenJournal` (the journal, its
  people, the tempo corrector) while it's open, keyed by the host's
  `generation` so each open builds every model anew, and the journal
  screen while it isn't. A command reads `host.opened` and shows
  nothing of a journal without one; one that needs what a main window
  shows (a song chosen) is dimmed in another window, never hidden, so
  the menu keeps its shape (HIG, *The menu bar*). A menu of the app's
  own whose every item needs the journal keeps them, dimmed, so it
  never opens empty (`SongCommands`).
- **The journal is the app's, not the library's:** the host opens
  `Journal/` in the app's own folder in Application Support (a UI
  test's, `UITestJournal.appFolder`, in its library's temporary
  folder). Why it didn't open is the journal's `OpenFailure`, which the
  screen says in a sentence, with Show in Finder; once Try Again
  failed, Start Over asks, then sets the journal aside
  (`JournalHost.startNewJournal`), which the host refuses where this
  build doesn't offer it (`offersNewJournal`), whatever asks. The
  screen, and any copy about what the journal keeps (a read or save
  that failed there), says "practice history", never "journal", the
  Journal page's word. A journal that started afresh, or a library's
  own journal from builds before, is said once over the main window
  (`StartedFreshAlert`, from the host's `notice`), each in words of its
  own, briefly, and in full in Help › What Started Again
  (`StartedAgainView`), once shown.
- **A failed save closes the journal** (the Journal module's
  `CLAUDE.md`, *Writes and reads*); the host hears it (`onClose`),
  sorts it by what stands in the way of the journal's folder
  (`Journal.whyUnavailable(in:)`), and every window shows the journal
  screen until Try Again opens it afresh. Nothing reloads in place.
  The banner forgets what failed in the journal that closed, and what
  failed elsewhere that, tried again under the next journal, fails in
  one (`LibraryProblems.journalClosed()`): work holds the journal it
  was given, the one that closed.
- **A practice history an earlier build kept is updated before it is
  read** (`PracticeHistoryUpdate`, one for the app on `OpenJournal`,
  and a part in every switch): when this build sums up a person's
  practice another way (the Journal module's `CLAUDE.md`, *Derived
  data*), the launch, or choosing them, begins an update, and each page
  that reads what it sums up (Today, so Start waits, Progress, the
  Journal page, the Daily Quiz and the report's sheet) shows in its
  place how far it has come, or that it failed, with Try Again
  (`waitsForPracticeHistory`). A switch stops the update of the person
  switched from as it closes what is open for them, and begins one for
  the person chosen; the host stops it before it opens the journal
  afresh for another library (`libraryChanged`), as its writes would
  land beside the new journal's. Every write of an update stands on its
  own, so the next begins from the start. A new page that reads those
  sums waits too.
- **A model that reads those sums waits while they update**, wherever
  it reads: in its page's `.task`, or in `readAgain()` after Try
  Again's work, which reads every page while their views wait. The
  journal throws `derivedFactsUpdating` for such a read, and the banner
  hears it as `LibraryProblems.JournalFailure.updating`
  (`OpenLibrary.journalFailure`): never said, nothing to try again, the
  model keeping what it showed. Its page reads again as it shows once
  the update ends. Read them only through `problems.attempt` or
  `problems.read`, so a new reader waits the same way.
- **The host holds `journal.lock`** in the app's own folder for as
  long as the app runs, so a second copy says the journal is open
  elsewhere instead of opening it.
- **Where it's tested:** the state's transitions, the lock and why an
  open fails in the package (`JournalStateTests`, `JournalLockTests`,
  `JournalOpeningTests`, `SettingAsideTests`); the screen in every
  scene, Try Again, Start Over and a failed save in
  `JournalUnavailableUITests`, the started-fresh notices in
  `JournalUITests`, and the practice history's update in
  `PracticeHistoryUpdateUITests`, each set up by
  `PRACTICEKIT_UI_TEST_JOURNAL` (`FixtureLibrary.journal`:
  `unopenable`, `save-fails`, `earlier-version`, `kept-in-library`,
  `practice-history-out-of-date`,
  `practice-history-out-of-date-read-fails`). The same variable fails
  one kind of write for the suite of the screen that makes it:
  `trash-note-refused`, `status-refused`, `rename-refused`, and a
  reply taken in, `reply-read-fails`, `reply-refused` and
  `reply-closes-the-journal` (`ReplyTakeInUITests`).

## Who's practicing

One person practices at a time, in the whole app. Choosing someone
else is one step over every part that joined the switch
(`PersonSwitcher`, in the package's Journal module, whose `CLAUDE.md`
holds its rules): each part stops all it sounds, then saves the
person's pending changes, then closes what is open for them, then
builds anew for the one chosen (`PersonSwitchParticipant.take`).

- **A screen's model lives in the window's `PersonModels`,** which the
  building stage throws away and makes anew for the one chosen. The
  detail column is keyed by its `id`, so the screens' sheets close and
  their `.task`s stop. A screen reads its person once, in a plain
  `.task`, from its model (`models.personal.person`), never on a change
  of who's practicing.
- **A window-level model follows the person instead of being rebuilt:**
  Play, the looper, the play-along and the scale listener live in
  `WindowModels`, whose stages stop, save and close them
  (`WindowModels.take`) and point Play at the one chosen; so does the
  session flow, which no switch meets open. A sheet the window presents
  outside the detail column (the report being made) is closed there
  too, and a read outside it keys on `models.personal.id`, as
  `AsksAboutOnlineLookups` does.
- **An app-wide part joins on its own:** the metronome, the pedals and
  the tuner are kept by `PracticeKitApp` and joined by `JournalHost` to
  each journal's people as it opens, one that keeps the person's
  settings in the journal (`JournalBound`: the pedals) bound to it
  first and let go as it closes; another scene's part joins as its view appears
  and leaves as it goes (`ReviewTakes`). A part is held weakly, so keep
  it; a stage runs synchronously and never posts a notification or runs
  a modal.
- **A person's own settings are the preferences' model**
  (`PreferencesModel`, one for the app, in every scene's environment):
  the host binds it to each journal and joins it first, so it reads the
  person chosen before any part reads a setting of theirs. A reader
  reads it as it uses the value (the tuner's input, Play's amp, a
  take, a step's chime), never a copy made at init, and a control
  writes through `set(_:to:)`, disabled while `canChange` is false.
  Its failures are said through `PreferencesSaying`, with the person's
  name once someone else practices. Its rules are unit tested
  (`PreferencesModelTests`); what each screen shows of them as someone
  else is chosen, in `PersonPreferencesUITests`.
- **A session holds who's practicing** until its summary closes
  (`SessionHold`): a choice meanwhile is refused, and the person menu
  and File › Who's Practicing say what's left to do.
- **Where it's tested:** a switch's rules in the package
  (`PersonSwitchTests`, `PersonSwitcherTests`); the app's side in UI
  tests, each reading what a screen shows once someone else is chosen.
  A part's stages are in `PersonSwitchUITests` (the tuner's in
  `LaunchTunerUITests`, the Review window's in `WhoIsPracticingUITests`);
  the hold, the person menu, File › Who's Practicing and a window joining
  and leaving in `WhoIsPracticingUITests`; adding and removing people in
  `PeopleUITests` and `SettingsUITests`. `PeopleModel`'s own rules
  (remove's order, the held sentence, the adding note) have only UI
  tests: the app target has no unit tests, and issue #327 moves them
  into the package.

To add a model with a person's state:

1. Add it to `PersonModels`, built in its `init` for `person` with the
   `PersonProblems` made there, never `library.problems`.
2. Read it in its screen's plain `.task`, or, if the window shows it
   outside the detail column (the sidebar, a menu), in
   `PersonModels.read()`; and in `readAgain()`, which reads anew after
   Try Again's work.
3. If it sounds, stop it in `PersonModels.stopSounds()`, which the
   stopping stage calls; if it holds unsaved work, save it in
   `WindowModels`' saving stage.
4. Reach it from MainWindow's accessors, and hand its screen nothing of
   the person but the model.
5. If it joins as a part (`PersonSwitchParticipant`), give what it does
   a UI test: choose someone else and read the outcome on screen, in
   `PersonSwitchUITests` or the suite of the scene it lives in. The
   package's tests can't reach a part the app makes.

Where a failure is said:

- **The banner** (`LibraryProblems`, with Try Again): a read or save
  that failed, through `PersonProblems` for a person's work, said with
  their name once someone else practices (`personSwitched(to:)`).
- **A note in the banner** (`LibraryProblems.tell`), for what was done,
  or couldn't be, with nothing to try again: what the sweep of earlier
  imports put in the Trash (`SweptTracks`), a song a drop couldn't
  give (`DroppedSongs.Taken.notice`), takes a journal opened
  couldn't list (`TakeRows.writeWaiting()`, or a take saved after it
  opened, `.notKept`), and a press of a pedal only someone else set up,
  once each time someone is chosen (`PedalsModel`), each with what to
  do. A note for the person practicing alone, as that pedal's is, is
  told as theirs (`PersonProblems.tell`): choosing someone else takes it
  back, and it is said once however often it is told. A
  note waits behind a failure the banner shows, said once that is put
  away (`LibraryProblems.dismiss()`), so it is never lost to one.
- **The model's own sentence**, shown where it happened, for what can
  be put right there: `PlayerModel.takeProblem` (a take that couldn't
  be muted or deleted, with Show in Finder for its folder),
  `SessionFlow.problem`, Play's `.unavailable`; an import's (`ImportFailure.explanation`, the
  queue row's text and what VoiceOver says as the import ends), and an
  export's (`ExportFailure.explanation(for:)`, each song's line in
  `ExportReport.problems`, which the sheet shows as the export ends).
- **An alert**, for what failed after its screen went:
  `PlayerModel.sayTakeNotSaved`, for a take whose song went to the
  Trash as it was recorded (one stopped, or whose song was only left,
  is said in the banner, Try Again saving it); and at Quit
  (`QuitSaves`, which the app delegate asks however Quit came: ⌘Q, the
  Dock or a logout), once every save waiting is made, for a save the
  banner still holds
  (`LibraryProblems.lost(by:)`), a take's row waiting for the journal
  (`TakeRows.waiting`), and a reply a review window would lose
  (`ReviewModel.lostAtQuit`). A sheet whose export or copy is
  still working blocks Quit before it asks, as a sheet does on any Mac
  (`ExportRun.isWorking`), so the work is never asked about there.
  Every other window's export sheet blocks it too meanwhile
  (`QuitSaves.anExportWorks`): a Quit one sheet blocks still closes
  every sheet that doesn't, and, never asked, the app has nothing to
  bring one back by.
- **`Mistake.report`**, for a refusal the caller ruled out: never the
  person's, so it names no one.

When something still shows the last person's state after a switch,
ask: is its model in `PersonModels`, or window-level or app-wide (and
then does a stage reset it)? Is it drawn outside the detail column,
which isn't rebuilt? Does its view read who's practicing from its model?
Is its read a `.task` in the detail column, which a switch cancels, or
an unstructured `Task`, which it doesn't? And is its failure saved
through `PersonProblems` or `LibraryProblems`?

## Settings

A person's own settings are kept with them in the journal, never in
`UserDefaults`: their preferences (*Who's practicing*,
`PreferencesModel`), which are everything in Settings › General but the
update check, the pitch of A, the sound devices they chose, and what a
screen keeps for them (the song's volume, the loop's lead-in and rest,
the looper and the block key open, knobs as sliders, Keys or Modes);
their rigs and pedals; and Today's second sitting waiting. Someone else
chosen finds theirs, and a removal takes them. A UI test sets one by launch argument (`-opensOnTuner NO`),
which `UITestPreferences` reads over whatever each person kept, as
`UserDefaults` reads a launch argument over the app's settings. What
follows is the Mac's own settings: the library's place, windows'
state, what import keeps.

macOS keeps an app's settings by its bundle identifier. Where a setting
lives is three layers deep, each for a reason:

- **The Debug build has an identifier of its own**
  (`io.github.jacob-delgado.practicekit.debug`, the Debug configuration's
  `PRODUCT_BUNDLE_IDENTIFIER`), so no Debug process, a UI test's app, a
  preview's host or `just run`, touches a person's PracticeKit settings,
  not even what AppKit and SwiftUI keep there themselves (window frames,
  column widths), which no API redirects. Before every UI test run,
  `scripts/check-app-settles.sh` refuses a Debug build with the released
  app's identifier.
- **A UI test's settings start empty** at each launch but a relaunch,
  which keeps them as a person's does (`UserDefaults.uiTests`), so a
  test starts from the defaults whatever the one before it changed.
  The window layouts AppKit keeps in the Debug app's settings are
  forgotten at the same launches (`UITestLayouts`), so a test's windows
  open at their first size (`LayoutUITests`).
- **A preview's settings are the previews' own**
  (`UserDefaults.previews`): a preview never shows what the Debug app
  was set to, and a click in a live preview stays out of it.

`AppSettings.store` is whichever of these the process has, and every
setting is read and written there:

- `@AppStorage` names it (`store: AppSettings.store`). The app's own and
  its commands' `@AppStorage` have no view environment, so a
  `.defaultAppStorage` wouldn't reach them.
- A model reads and writes it. One a preview builds with settings of
  its own takes them as `defaults`, defaulting to `AppSettings.store`
  (`PeopleModel`).
- SwiftLint refuses the rest, in the app and the package:
  `UserDefaults.standard` or `UserDefaults()`, `.standard` handed in as
  defaults or a store (`settings_in_store`), an `@AppStorage` without
  a store (`app_storage_store`), and one whose key isn't an
  `AppSettings` constant (`app_storage_key`), where each of the Mac's
  keys is named once with what it keeps. Only `UITestLayouts` reaches
  the standard defaults.

So a new setting needs only the store, and a new scene nothing: its
window's frame stays in the Debug app's settings and is forgotten at
the next UI test launch.

## Previews

A preview is how a change to a view gets looked at: Claude renders it
through Xcode (`RenderPreview`, root `CLAUDE.md`, *Working through Xcode*)
and checks the picture against the HIG. A view without one ships unseen.

- **Every file that declares a `View` has at least one `#Preview`**, named
  for the state it shows (`#Preview("Empty library")`).
- **So does every file that presents an alert or a dialog, View or not**:
  one whose code calls `.alert(` or `.confirmationDialog(`, or makes an
  `NSAlert(`. Its title, message and buttons are written there and show
  in no other preview. An alert presented in a preview crashes the
  preview's host (Xcode 27.3), so the preview draws them with
  `AlertWords`, one preview for each message a person can be shown, from
  the same named strings the alert reads (`SessionFlow.tooShort`,
  `ReportFiles.couldNotOpen`). `scripts/check-previews.sh` holds that such
  a file has a `#Preview` and calls `AlertWords(` in its code, comments
  and strings aside; its header says what is exempt and why: a sheet,
  popover or inspector, previewed in its own view's file, and a call of
  the app's own alert function, whose file makes the `NSAlert`.
- **Cover the states a person can reach**: empty, typical, and long content
  (a long song title, many sections), plus any error or busy state the view
  draws. A screen's main view also gets a dark-appearance preview
  (`.preferredColorScheme(.dark)`); the rest draw light whatever the
  Mac's appearance (`AppEntry`), and `RenderPreview`'s Color Scheme
  variant draws any of them either way.
- **Sample data is code.** Never the person's library, and no network,
  audio device or model download: build models with their offline or silent
  initializers, as `ModePanel`'s preview does. A screen that needs a
  library opens an empty one in a temporary folder (`OpenLibrary.empty()`),
  and one that needs the open journal's models a journal in memory
  (`OpenJournal.preview(on:setUp:)`), never the person's own; those
  functions are debug-only, and Swift type-checks a preview in every build,
  so the preview goes in `#if DEBUG`. Sample data two features share goes in
  `App/Sources/Previews/`.
- **Frame what isn't a window.** A row, panel or sheet gets the size it has
  in the app (`.frame(width:)`), so the preview shows its real layout.
- **A preview that cannot render is a bug in the view**: it reaches for
  something it should be handed. Inject the dependency rather than skip the
  preview.
- **A preview runs inside the app.** Xcode launches the whole app to host
  it, so app startup runs first; under previews `AppEntry` starts a bare
  host instead of `PracticeKitApp`, which keeps a preview from opening the
  person's library or the microphone. Its settings are the previews'
  own (*Settings*), so a click in a live preview changes none of the
  Debug app's. If every preview fails, look at startup before the views.
- **A `List` row a function or view of the same file builds sits in a
  stack of its own** (`HStack { row(step) }.tag(step.id)`), with the row's
  `.tag` on the stack, where the list reads a selection. The preview build
  recompiles the previewed file's declarations, and a row whose type is
  one of their opaque `some View`s crashes SwiftUI's list (`fatalError` in
  `TableViewListCore_Mac2.swift`) while the app runs it fine. A row built
  inline, or by a view from another file, needs nothing; nor does a list a
  preview shows empty, until a preview shows its rows.
- **The preview build swaps every literal for a value Xcode can edit live**,
  which makes long expressions slower to type-check. A body that builds can
  still fail in a preview with "unable to type-check this expression in
  reasonable time": split its modifier chain.

## HIG, made concrete for this app

The agreed screens, flows, practice method and journal model are in
`docs/design.md`; build to it, and update it in the same change when a
decision changes.

The root's binding references apply; these are the decisions already made:

- **Standard Mac structure**: a `NavigationSplitView` with the library in the
  sidebar; transport (play, loop, speed) in the toolbar; the mixer in an
  Inspector (`.inspector`); preferences in a `Settings` scene with an
  Advanced pane. Use system controls before custom ones.
- **A window whose page draws its own title hides the toolbar's**
  (`.toolbar(removing: .title)`), so the title isn't said twice, one
  above the other, and keeps its window title (`.navigationTitle`,
  naming what it shows), which the Window menu, Mission Control and
  VoiceOver still name it by: the removal is visual only (Apple's
  *Customizing window styles and state-restoration behavior in
  macOS*). Every page of the main window draws its own (its title
  style, or an empty state's), so the detail column hides it for all of
  them, a new page too; the Review window hides it where it shows its
  person's practice. A window that draws none (the Metronome, the
  Tuner, Settings) keeps it. The subtitle goes with the title, so a
  page says on itself what a subtitle would (SwiftLint's
  `no_navigation_subtitle`).
- **Keyboard first.** A guitarist's hands are on the guitar, and a
  page-turner pedal sends keys. Space always plays and pauses, Return and
  Delete are Clean and Miss in a session, and no text field takes focus by
  default: a field opens from a button when the person asks for it. Every
  screen's UI test proves its keys.
- **A grid of cells is one control**, as Calendar's month view and
  Finder's icon view are (`JournalCalendar`). Tab reaches it once:
  `focusable(interactions: .edit)`, which Tab reaches with Keyboard
  navigation off too, and its cells' buttons `.focusable(false)`. The
  arrow keys move within it (`onMoveCommand`), Space or Return acts on
  the cell the keyboard is on, drawn as chosen while the grid has the
  keyboard, never ringed (`focusEffectDisabled()`; the HIG's *Focus and
  selection*: a highlight in a collection, a ring for a field), and
  VoiceOver follows it (`@AccessibilityFocusState`). What a cell's
  Control-click menu does, the menu bar does for the cell the keyboard
  is on, as with Keyboard navigation off no button takes the focus.
- **Space is a plain-key shortcut, and wins over Full Keyboard Access.**
  With Full Keyboard Access on, Space presses the focused control; a
  window or sheet whose Space plays (`.keyboardShortcut(.space,
  modifiers: [])`) takes it first, so there a focused button is pressed
  by VoiceOver's action (Control-Option-Space) or the pointer instead. A
  guitarist's free hand reaching for Space to play is the more common
  case. A field takes its own keys back while it is open: the sheet
  drops its Space, T and Escape shortcuts (`TempoSheet`), so they type
  and cancel. A field that can type while a menu's arrow-key shortcut
  is live dims that command through `TextFieldTyping`, so the arrows
  move the caret: Click Slower and Click Faster (⌃⌘↓/↑) beside the
  Goals field, and Previous and Next Step (⌘←/→) beside a minute
  drill's count.
- **Every command has a menu item**, and every keyboard shortcut appears in
  the menu bar (`.commands`). Space plays and pauses; `[` and `]` set the
  loop; arrow keys nudge speed. Page-turner pedals send key presses, so they
  work through the same shortcuts. A question's answer keys are the
  Answer menu's (`AnswerCommands`: the Daily Quiz's 1 to 4, T and F, the
  ear check's 1 and 2), each named for the answer it gives and dimmed
  while no question in front asks; a view publishes its answers
  (`\.answers`) and gives its buttons no shortcut of their own. The
  flash card's keys are the Cards menu's (Return, Delete and P), and the
  card names each beside its button as a key cap (`KeyCap`) and in the
  button's help tag, "Show Answer (Return)", as a person looks at the
  card, not the menu bar, to learn them.
- **The File menu keeps the HIG's order** (*The menu bar*, File menu:
  New, Open, Close, Save, Duplicate, Rename…, Move To…, Export As…,
  Print…): what makes something new and Open beside New Window, then
  Close; what comes into the library; then what goes out, Send Reply…
  too; Who's Practicing, which the list doesn't name, at the end. What
  acts on the song chosen (renaming it, its artwork, tempo and tuning,
  its status, its tab and lyrics files, the Trash) is the Song menu's,
  after Go and before Playback (`SongCommands`), its order pinned by
  `SongMenuUITests`, as Music and Mail give what they act on a menu of
  its own. SwiftUI places a group by the system's
  (`CommandGroupPlacement`), and a window app's File menu has no Save
  group, so nothing placed beside `.saveItem` shows: what follows Close
  goes before `.importExport`, what goes out before `.printItem`, and a
  group placed before one and one after it meet with no separator, so a
  group that needs one ends with a `Divider()`. Two groups placed alike
  appear in no order SwiftUI documents (Send Reply…'s own group, before
  `.printItem`, came before the exports'), so what must follow an item
  goes in that item's group, even from another window's command.
  `LibraryWindowUITests.testTheFileMenuKeepsTheHIGsOrder` pins every
  item and separator; a new File item goes in its group, and in the
  test's list.
- **A submenu's title stays available; its items dim.** The HIG asks it
  (*Menus*, Submenus: a submenu "remains available even when its nested
  menu items are unavailable", so people can open it and learn what it
  holds), and AppKit keeps the title enabled whatever SwiftUI's
  `.disabled` says: on a `Menu`, `.disabled` dims its items. So a
  submenu lists its items while they're dimmed, never an empty menu
  (`AddToSetlistMenu`), and a UI test reads them with it open
  (`enabledItems(in:of:)`, "Song Status › Mastered"), never its title's
  `isEnabled`, which on CI (2026-12-22) stayed true.
- **SF Symbols and system colors** only; no hard-coded colors. Both
  appearances (light and dark) must work. The one exception is the
  hardware Play draws (the pedals, the board they stand on, the amp
  head and its cabinet, their knobs, in `RigBoard.swift` and
  `Knob.swift`): a pedal's enamel, an amp's tolex and gold panel are
  the same in any room's light, and a system color there would draw a
  gray box, not a pedal. The amp head and its cabinet, as dark as their
  tolex, sit inside a `.separator` hairline, which keeps their edges on
  a dark window, and every text and control around the hardware stays
  the system's. Words drawn on the hardware (a pedal's On or Off, its
  name, a knob's label) meet 4.5:1 against the finish under them, at
  its lightest, on and off, measured and written beside the colors
  (`PedalView.Finish`), as the audit never checks them: they are hidden
  from VoiceOver, which hears the control instead. A pedal that's off
  fades its paint, never its words. SwiftLint's `system_colors_only`
  refuses a color made from numbers elsewhere, SwiftUI's `Color`,
  AppKit's `NSColor` or Core Graphics' `CGColor`, but for one written
  exception: a system color measured under the contrast its use needs
  in one appearance is replaced there, saying so above a
  `swiftlint:disable:next system_colors_only`, as the fretboard's Home
  orange is in the light appearance, where `.systemOrange` measured
  2.1:1 on the board, under the 3:1 a mark needs, and so is the app's
  one green (`.success`, beside `TintedIconLabel`), where the system's
  measured 1.95 to 2.2:1. A mark of something done right, passed,
  practiced or in tune is `.success`, never `.green`, which stays for
  a person's chosen color, a chart's categories, a level meter and
  the tuner's faint in-tune band.
- **Type has three roles, one face each**, so a person tells at a glance
  whether they are on a page or in a dialog over it. Each role is one
  modifier on the title's `Text`, which sets its face and marks it a
  heading, so VoiceOver moves by the titles a sighted person sees
  (VO-Command-H, the rotor's Headings):
  - a screen's own title is New York, Apple's serif, and nothing else is:
    `.pageTitleStyle()` for a page, `.paneTitleStyle()` for a pane inside
    one (the song in the player, a key or mode opened in Learn, a setlist
    opened in Setlists) or for a window that isn't a page (the Review
    window);
  - everything presented over or beside a screen (sheets, alerts,
    confirmation dialogs, popovers, menus, Settings, the sidebar and the
    toolbar) is the system font, as the Mac's own dialogs are, and a
    sheet's title is `.sheetTitleStyle()`;
  - all other text uses the system's text styles. A fixed point size is
    only for text drawn inside a figure, sized to it (fret numbers, a
    chord box's fingers, a beat light), or for a readout read from a
    distance, as from the guitar, past what a text style's size reaches:
    the tuner's note, a clock, a tempo, the quiz's score.

  The roles' fonts are private to `PageTitle.swift`, so the compiler
  refuses a title's face without its modifier, and SwiftLint's
  `serif_only_in_titles` refuses the serif outside that file.
- **Empty states** use the HIG layout (symbol, title, explanation), built
  from plain views: `ContentUnavailableView` draws its symbol inside the
  title's accessibility element and fails the contrast audit.
- **Secondary color only for large text.** The system secondary gray fails the
  audit's contrast check at body size on some displays (CI's did), so body
  text uses the primary color; secondary is for titles and larger, for
  decorative symbols hidden from accessibility, for a drawn chart's axis
  labels (bar and fret numbers), as Swift Charts draws its own, and for
  a sidebar count drawn as a row's `.badge` draws one, in its
  place (`TrashHeader`: 4.46:1 light, the system badge's own gray, a hair
  under WCAG's 4.5:1; 5.9:1 dark; where the header's own gray was
  1.9:1). The system draws some body text gray on its own: a switch's
  description (the second `Text` of its label), a grouped form's footer
  and a `LabeledContent`'s value in a `Form` (outside one, as under a
  chart, the value is primary); give each `.foregroundStyle(.primary)`.
  A label's second `Text` is drawn small as well: give it `.font(.body)`
  too. On the sidebar's glass (its bars), the hierarchical `.primary`
  keeps the glass's vibrancy and draws gray, 4.2:1 for the person's
  name: give text there `Color.primary`, the label color itself, as
  `PersonMenu` and the Settings… link do. Red or green text is
  fainter still: a problem or a success is `TintedIconLabel`, primary
  words behind a red or green symbol.
- **A graphic that carries meaning meets 3:1 against what is behind
  it**, in light and dark, as WCAG asks of non-text contrast (1.4.11):
  a progress strip, a mark, the outline of what is still to come.
  Measure it in light and dark renders of its preview and write the
  ratios beside its colors, as `BarDisplay`'s `Strip` does. A progress
  track draws what is done in the label color (`.primary`) and what is
  to come outlined in it; the accent (`.tint`) marks only what is
  current, as the Mac marks a selection: steps done in the accent too
  would leave the step on indistinguishable from them. What is current
  stands out by its shape too, taller and outlined in the label color:
  the accent alone fails a person who can't tell its hue from the
  label color's, and a yellow or graphite accent is all but as light as
  the ground (`Strip`'s fill, 1.4:1 in yellow). The system's
  grays fall short of 3:1 there: the bar's empty track in the
  quaternary gray measured 1.8:1, the secondary gray 2.4:1 in the
  light. Apple's audit enforces it on a Retina run, in an element whose
  contrast it measures; no lint can, as a color's contrast depends on
  what is drawn behind it. Where the audit can't (the bar's display,
  left out on its material, *Accessibility is enforced*), the renders'
  numbers beside the colors are the check.
- **Never draw text or a lone mark in the accent color yourself.** Text
  on a highlight uses the system's selection styles; a mark that carries
  meaning has a second cue (shape, outline in the label color, a symbol)
  and holds 3:1 with every system accent, checked with yellow and
  graphite. Why: the person picks the accent in System Settings; white
  on yellow reads at 1.5:1. The Keys circle outlines its key's chords in
  the label color over a faint fill of the accent (`CircleOfFifths`),
  with previews in yellow. SwiftLint's `no_white_on_accent` refuses
  white and the accent in one chain of modifiers, either first, help
  tags and comment lines between them or not; white over the accent in
  a trailing closure, a `ZStack`, a ternary or past a blank line in the
  chain it can't see, nor a mark's contrast, which depends on what is
  behind it: a preview with `.tint(.yellow)` is the check. It changes
  `.tint` and the system's controls, not `Color.accentColor`, which
  follows only System Settings, so draw an accent mark with `.tint`
  where a preview should show it.
- **A number stepped up and down is `PlusMinus`**: − and + buttons either
  side of the value, named for what they do ("Lower Key", "More Minutes").
  Never a `Stepper`: its small gray arrows fail the contrast audit, and one
  control everywhere looks and works alike.
- **A date is typed in a field**, for now: a `DatePicker` takes
  `.datePickerStyle(.field)`, its month, day and year typed or stepped
  with the arrow keys. Apple advises `.stepperField`, the Mac's
  default, "unless your app requires hiding the stepper", and here it
  does until Apple's audit can name the stepper's role: on macOS 27.2.1
  and later it fails the arrows as "Unknown role" (the Share Practice
  Report sheet's From and To, and a suggested goal's By), while CI's
  27.0.x passes them, and `.compact` draws the same arrows and fails
  alike (2026-12-27). Hiding them costs little: the field keeps keyboard
  and VoiceOver adjustment, and every date the app asks for is a day
  near today. Once the audit names the role, the stepper comes back and
  the rule goes. SwiftLint's `date_picker_field` refuses a picker
  without the style chained after the call: on its closing line or the
  modifier lines after it, past comment lines, never in a comment. It
  reads the call's arguments and a modifier's nested two deep, and a
  trailing closure for the label; it refuses what it can't read (a
  call or modifier nested deeper, a string holding a lone parenthesis
  or brace, a modifier whose closure runs on unclosed before the style,
  the type named otherwise, `DatePicker.init`): put the style first, or
  build what's nested apart.
- **A week starts on the Mac's first day of the week**, as Language &
  Region sets it, read through `Calendar.current` (`firstWeekday`,
  `dateInterval(of: .weekOfYear, for:)`): Today's week, the Journal's
  calendar, Progress's weeks and its feelings chart, and the columns of
  When you play cleanest. The app has no setting of its own, so a
  person sets it once for every app, and no code names Sunday or
  Monday. A span counted from today is said in days, never as a week
  (the report sheet's "Last 7 Days"), so it means the same days to
  whoever reads it, whatever their Mac's first day. One still breaks
  it: Progress's "Week" range, which is the last 7 days, is renamed
  "Last 7 Days" in 0.5.1.
- **A disclosure opens from its title too**, as a Mac disclosure's does
  (Finder's Get Info): `Disclosure`, never SwiftUI's `DisclosureGroup`,
  which opens only from its arrow, so a click on the title that looks
  like it opens the group does nothing. VoiceOver still reads the
  system's disclosure, open or not, and Full Keyboard Access reaches its
  arrow. SwiftLint's `title_opens_disclosure` refuses a `DisclosureGroup`
  outside `Disclosure.swift`.
- **Copy is plain and short**: "Slower" and "Key", not "time ratio" and
  "semitones", in primary UI.
- **A duration is spelled out in a sentence or a summary** ("Practiced on
  4 days: 95 of 120 minutes", "7 minutes, 40 seconds"); a control, a
  chart's note and a list's row may say "min", where space is short and
  the row's shape says what it counts ("15 min", "22 of 30 min planned
  · 14 clean"). Past a plan, the minutes come first ("40 min, 30
  planned"): "40 of 30" reads as a share.

## Accessibility is enforced

- Every control has an accessible name (`.accessibilityLabel` for icon-only
  buttons); decorative images are `.accessibilityHidden(true)`.
- A label view hidden by `.labelsHidden()` is still the control's name.
  An `.accessibilityLabel` in the same words is joined on: on CI
  (2026-12-21) the song volume slider was named "Song volume, Song
  volume", and a query for "Song volume" found nothing. Whether other
  words are joined on too, or read in its place, hasn't been checked,
  so neither is relied on: a hidden label is the whole name:
  `Picker("Type, scales", …)`, never `Picker("Scales", …)` named
  "Type, scales" again. SwiftLint's `label_named_twice` refuses a
  control hidden and named again, whatever its label's form or words:
  the name after `.labelsHidden()`, on its line or a line of its own,
  with only lines that start with a modifier, a comment or an argument
  carried on (`"`, `)` or `+`) between, up to a line whose own chain
  makes the view an element (`.accessibilityElement(…)`,
  `.frame(width: 80).accessibilityElement(…)` or
  `.overlay { Color.clear }.accessibilityElement(…)`), past which the
  name is a container's own; never at one inside a closure (an
  `.overlay`'s), a nested argument
  (`.background(Color.clear.accessibilityElement())`), a string or a
  comment. Before an element, an argument or closure holding
  parentheses or braces of its own (`.frame(width: max(a, b))`) isn't
  skipped, so the name is refused: put the element on a line of its
  own. It doesn't see anything else on `.labelsHidden()`'s line
  (`.labelsHidden().frame(width: 80)`, a comment), the name on a line a
  modifier starts (`.frame(width: 80).accessibilityLabel(…)`), a
  modifier between whose closure or argument runs on in a line starting
  otherwise (`.onHover { over in`, a ternary `isOver ? "a" : "b"` on its
  own line), or the name given before `.labelsHidden()`, so look for
  those yourself. It wrongly refuses a name given to a view the
  control is an argument of, as the `)` closing the argument on a line
  of its own carries the scan on: build the control apart from the
  argument.
- A container the user moves through is a labeled container
  (`.accessibilityElement(children: .contain)` plus a label), applied after
  layout modifiers like `.frame`, which otherwise wrap it in an unlabeled
  group.
- A popover is presented named, `.popover(named: "Song status",
  isPresented: …)`, which names its window: SwiftUI leaves a popover's
  own window without a name, which VoiceOver can't say and the audit
  fails ("Element has no description"), and a label on its content
  doesn't name the window. SwiftLint's `named_popover` refuses a
  popover presented any other way.
- Full keyboard access, VoiceOver and Reduce Motion work.
- `app.auditAccessibility()` (in
  `App/UITests/Audit/AccessibilityAudit.swift`) runs Apple's audit and
  ignores only what the app cannot change:
  - the disabled layout groups SwiftUI creates, which have no label to
    give, and slider thumbs;
  - Swift Charts' own elements (its data points, and the spans of days
    it reads a long chart out in), whose role the audit doesn't know,
    told by the chart's tree;
  - the system field editor behind a focused text field (a parent/child
    issue with no element);
  - a tooltip left showing, which is the system's;
  - everything behind a sheet, which VoiceOver can't reach until it closes;
  - contrast it cannot measure: text not drawn whole (cut off by the
    window or a scroll view around it, running on under the bottom bar,
    or covered by a popover, a menu or a window in front, decided by
    the element's frame alone; a sheet is drawn over the bar, so its
    text there is checked), on the system's translucent materials
    where it depends on the window behind (an alert's sheet, whose
    message the audit failed at 7.8:1 as drawn; the bottom bar's
    display, at 10.1:1, but not the rest of the bar, which passed; a
    window's title, which AppKit draws in its title bar, the audit
    failing Settings' "General" and "Pedals" at 5.9:1 as drawn and
    passing the other tabs' titles alike; and the label of the
    sidebar's selected row, below), what the window's picture draws
    readably in the sidebar, a popover's own window and the inspector
    column (below),
    a text the picture draws readably, wherever it stands (below),
    or anywhere on a 1x screen like CI's, where small text antialiases
    to gray.

  **Contrast is checked on a Retina screen only**, so by the touched
  screens' suites run on a Mac before a push, and never on CI's 1x
  runners: a 1x screen measures no contrast. So the gate is a run in
  the Mac's own look, its appearance and accent, on a Retina screen; a
  screen a change touches in color is run in Light Mode too, and with
  the yellow and graphite accents where it draws an accent mark of its
  own, which is what those runs are for (*Writing one*). The filter
  reads the scale from the audited window's
  picture, its pixels against its points: the picture's image size,
  which macOS 27.3 gives in pixels too, read 1 on Retina, and until
  2026-12-24 no contrast issue was ever checked. Two guards keep that
  from happening again. Each audit fails when the scale it reads isn't
  the backing scale of the screen the window is on, and names that
  screen: a window on a 1x monitor beside a Retina laptop is read, and
  left unmeasured, at 1x. And
  `AccessibilityAuditUITests.testAFaintTextFailsTheAudit` shows a text
  too faint to read (`PRACTICEKIT_UI_TEST_FAINT_TEXT`), under the
  columns, in the bottom bar outside its display, under the columns
  again with its top off a whole point, first in the mixer, on the
  inspector's material, and in the sidebar: last, on its own, drawn all
  but unseen (1.05:1), as a row's words past its icon, and as a word
  before a readable count in one text, and under the chosen song's
  name, on the selection's highlight. Each is judged by the window's
  picture, and the test fails unless the audit reports all nine, in
  Light Mode too
  (`PRACTICEKIT_UI_APPEARANCE`, *Writing one*), skipping itself on a 1x
  screen. It shows texts
  alone: the audit of macOS 27.3 raised contrast for texts only, none
  for a faint borderless button, symbol or symbol button beside the
  mixer's (2026-12-30), so the rules below for a control and a graphic
  on a material are held by `ContrastInPictureUITests`' pictures. A
  text the audit can't reach (hidden from VoiceOver, or not drawn
  whole) is measured in a light-mode Retina render of its preview, the
  text's color against what's behind it, 4.5:1 for body text.

  **The audit misjudges a text by what its glyphs draw.** It fails a
  text that reads well and passes it again, its color and ground the
  same: the Journal calendar's caption (`.caption`, 10.8:1 as drawn)
  in some forty placings (2026-12-26), failing with its frame's top
  off a whole point; a step's countdown, at body size (10.5:1), in
  eighteen audits (2026-12-27), failing at 332.5 and 333.5 and passing
  at 333.0; and the session's clock, on a whole point (14.9:1 in Light
  Mode), failing in every one of six audits showing 0:14 and passing
  in every one showing 0:03, 0:05 or 0:15, in the same frame, and
  still failing 0:14 moved half a point across (2026-12-30). No frame
  tells where it errs, so the filter judges every text it fails by the
  audited window's picture instead (`WindowPicture`): the color most
  of its frame shows, its ground, against the color most of its glyphs
  show, kept as a failure under 4.5:1. The picture reads a frame's
  ground as the color with the most pixels like it, a material's dither
  a level apart counted together, which heavy figures outnumber level by
  level, and the shades it takes across the frame, through pixels each
  within a few levels of every pixel beside it, as no edge's is, a
  glass popover lighter at its top than a line of text below
  (DrillStep's chords, 2026-12-30): a mark is measured against the
  shade that comes nearest it. Then its
  marks: the commonest color drawn, with its mixes with
  the ground within a point of it, its glyphs' edges; then the commonest
  of what is left, and so on, up to three. A mix further from the
  ground is drawn on something else, a chip or a badge inside the
  frame, and is a mark of its own. So is each run drawn solid in one of
  a mark's mixes, a fainter text of the same hue beside the first, as a
  faint count is beside graphite's gray icon: each pixel of an edge has
  one beside it standing further from the ground, a run's have none.
  Runs with two pixels or fewer between them are one drawing, as a
  symbol's thin strokes draw fainter than its thick ones. No canary
  shows a text on a chip inside its frame: SwiftUI gives a text's
  element the frame of its chip, padding and background and all,
  however it is grouped (2026-12-30), so `ContrastInPictureUITests`'
  pictures hold it.
  A text is measured only when its frame is one mark; an icon, a cover,
  a badge, a chip or a faint run beside a readable name would otherwise
  be measured for it. So a faint text still fails, and so does one the
  picture can't measure, where the audit's verdict stands. A text that
  reads well and fails where the picture can't measure it: find what
  the audit sees there, and leave it out only on evidence, its pixels
  where it passes and where it fails.

  **The filter fails closed.** It leaves an issue out only on positive
  evidence, the picture showing that what is drawn reads well; anything
  else keeps it, the audit's verdict standing. A frame that draws
  nothing but its ground, as words all but unseen draw, is kept, not
  taken for words that all read (the canary's unseen line, which the
  sidebar's rule left out); so is one whose marks the picture can't tell
  apart (more than three, a cover's), or that holds a mark too small to
  count of a color no mix of the others explains (a faint dot of
  another hue after a text), or whose ground shades and holds a run
  like the ground elsewhere in the frame but not the ground nearest it
  (a faint text as dark as the ground lower down), the ground settled
  only in its largest smooth stretch, so a faint shape with an inside
  apart from it holds such a run too (a faint dot or bar, a scroll
  bar's knob or a button's fill a text's frame reaches over, so a text
  a knob lies over fails its UI test though it reads well), or a frame
  of no place, or a picture of part of the window, whose scale reads 0
  and fails the audit. A rule needing a fact the filter lacks takes the
  stricter reading: a first mark whose label isn't known is a word,
  held to 4.5:1. An issue is
  settled by the windows' read, without looking its element up, only
  by where its element is (behind a sheet, not drawn whole, past the
  window): what the picture shows is measured in the frame of the
  element flagged, never in a read element of the same words, as a
  menu's, outside the windows read, may share them. A new rule leaves
  out only what its picture tests show reads well, each with a test
  that keeps the issue where it doesn't.

  **The app's own text on a material is measured, not left out.** The
  sidebar, a popover's own window and the inspector column hold what
  the app draws, on the system's material, where the audit failed text
  that reads well (a heading at 7.2:1, the mixer's footer at 12.5:1).
  What the audit fails there is judged by the window's picture, as
  every text is. A text is kept under 4.5:1, or inside the
  window where the picture can't tell it from what's beside it (an
  icon, a cover, a fainter run); so a `.secondary` caption added to the
  mixer fails. The sidebar's rows draw in the system's vibrant label
  colors, and each row's text holds its icon in its frame, its cell
  giving no frame of the icon's own: so every mark in a sidebar text's
  frame is measured, the icon's too, where it is drawn solid: a white
  name's edges pass through every gray between it and the sidebar. The
  icon is the first mark, no wider than the row is tall, the others
  drawn two points or more past it but for what is drawn on it (a song's
  cover and its note), and taller than they are beside it, above and
  below, as the sidebar sets a symbol larger than its letters (icons 13
  to 17.5 points tall, words 9.5 to 11.5), and is held to a graphic's
  3:1, and what is drawn on it to 3:1 against it; every other mark to
  the text's 4.5:1, and what is drawn on a first mark that isn't the
  icon to 4.5:1 against that mark. A short first word stands within
  its words' height, so it isn't the icon, but for one that reaches
  past them above and below (a capital with a descender before words of
  small letters alone): the label's widths below still tell it for a
  word, but under a label naming less than is drawn (a word hidden from
  VoiceOver) it is read as the icon and held to 3:1, as the picture
  alone can't tell it from a symbol.
  The first mark is an icon only where the marks after it hold the whole
  label (`LabelWidths`, measured in the system font, the words its
  label's, or its value's where the label is empty, as the system's rows
  give theirs, or, for a row and its cell, which give neither, their
  text's). Where the label is empty, says more than is drawn, or is
  drawn smaller, as in a sidebar set to Small, nothing shows the first
  mark isn't a short first word, and it is held to 4.5:1. The audit
  raised no issue for such a text, a short first word at 3.2:1 before
  words that read, in either appearance (2026-12-30), so no canary
  shows it: `SidebarContrastUITests`' pictures hold the rule. The
  sidebar is its outline and all in it, by the tree: the outline's
  frame runs past the window, over the bottom bar and the title bar,
  whose elements are judged as the window's.
  The system's rows pass, white at 14.9:1 beside icons at 4.6:1 in Dark
  Mode; what the app adds there, a badge, a count, a caption or a faint
  start, is measured with them, and a cover, of more than three marks,
  stays a failure where the audit fails its row. A song with no artwork
  shows the system's note as its icon, drawn as the system draws a
  row's, tinted with the accent and white on the selection (`SongRow`):
  on a gray tile it fell under a graphic's 3:1 on the light sidebar and
  on every selection, where the system's white itself reads 1.7 to
  3.4:1. So are a row and its
  cell, which AppKit calls disabled, and which hold the same. The
  sidebar's section headers, in AppKit's own gray at 2.2:1 in Dark
  Mode, are judged too: the audit hasn't failed one, and if it does,
  the header is drawn readably in the view, not left out.
  A control is kept under 4.5:1, its label being text, as a borderless
  button's faint label measures; a graphic, an image or a symbol,
  under 3:1, the contrast WCAG asks of one (1.4.11). One the picture
  can't measure, a bezel or a track and its knob around its label, is
  kept, as nothing shows it reads well; a disabled one is left out,
  which WCAG exempts (1.4.3) and AppKit dims. A text past the window's
  frame, as a popover's can run, is left out as any such text is: the
  picture holds only the window.
  What the system draws stays left out: a window's title and an
  alert's sheet. So does the bar's display, one element whose frame
  holds its words, its figures, its strip and its own ground, which
  the picture can't measure as one text: its previews' renders,
  measured, are its check. And so does the label of the sidebar's
  selected row, which AppKit draws white on its selection's highlight:
  the audit failed Today's at 3.4:1 as drawn in Dark Mode, the blue
  accent tinted by the sidebar's glass (2026-12-30), and the HIG asks
  an app to use the system's selection, not to change it. It is left
  out only as the picture shows it, every mark in its frame white on a
  ground that isn't the sidebar's, its edges read as the Mac blends
  text, at about gamma 1.8, which on the yellow selection lies up to
  eight levels off the straight line every other rule reads edges on,
  and only in the row and its cell: a text the app colors there,
  darker or fainter, as forcing a name's color did (`SongRow`), or
  puts in a group of its own, is judged as the rest of the sidebar
  is. On the yellow selection, though, a text within about 1.2:1 of
  the highlight is taken for its ground, and one within 1.1:1 of
  white for white, so either, in the label's own frame, is left out
  with it: there a fainter text is judged only from about two fifths
  to three quarters of the way from the highlight to white. The label
  is left out whatever the highlight's contrast, in every accent: the
  highlight is the person's accent, the white on it the system's
  drawing of it, as for every app, white on yellow at 1.6:1 and on
  graphite at 2.9:1 in Light Mode (`SelectionLabelUITests`). A kept
  issue's report on the selected row reads its frame twice: straight,
  as every other rule does, and as this rule does, so the label's own
  edges show as white and not as a second mark it never judged.

  Each exception says why in that file. Never widen the filter to make a
  test pass; fix the view. A pop-up menu fails the audit's action check, so
  a choice uses segments or radio buttons (`HomeNotePicker`,
  `ScaleChooser`).

## UI tests

### What a UI test is for

A rule the package decides gets a unit test there: it runs in seconds,
before every push and on every pull request, while the UI suite takes
over half an hour on four of CI's five macOS runners, and runs on CI
only nightly on `main` and on a pull request labeled `ui-tests`; before
a push, only the touched screens' suites run, here
(`.claude/rules/ci-cd.md`). A rule only a UI
test checks is found broken late, and at that price. A UI test checks
what only the running app shows:

- a flow a person does, and what a screen shows of its machine's state;
  each screen keeps at least one test that shows its state reaches it;
- keyboard and VoiceOver reach, and Apple's accessibility audit;
- a decision a view makes itself, such as what it dims;
- the app's glue into a rule: the callback, binding or menu command that
  calls it. A unit test whose double copies that glue, as
  `ClickOwnersTwoWindowsTests`' `Owners` copies the player's Play, pins
  only the package's side; the app's own call needs its UI test.

A UI test that is the only check of a piece of glue says so in its doc
comment, naming the app call and the unit test that pins the rule
behind it, as `ClickUITests.testTheClickFollowsASongsBeatsPlayingAndPaused`
does. A UI test goes for a unit test only once that unit test has been
watched failing with its rule broken, and only while a UI test kept
still checks the glue.

Every UI test costs a launch, seconds each in an hour-long suite, so
checks along one flow make one test: a check that needs the same launch
and path is a labeled step of the test already walking it (`// Act:
12/8`, `// Assert: four lights`), not a test of its own. Its name tells
the flow, and its doc comment lists what else it checks along the way.

### Writing one

- XCTest with `XCUIApplication`; one flow per test (above), marked
  `// Arrange`, `// Act`, `// Assert` like every other test, with a
  labeled step for each check along it.
- Each check carries a message naming what it expects, and a helper
  that asserts takes `file: StaticString = #filePath, line: UInt =
  #line` and passes them on. CI reports a failure as its message and
  line alone, so in a test of several steps a bare `XCTAssertTrue
  failed`, or one at a helper's line, hides which step broke.
- Launch with `FixtureLibrary(songs: […]).launch()`, never
  `XCUIApplication().launch()`: it gives the app a library it
  synthesizes in its own temporary folder instead of the person's
  `~/Music/PracticeKit`, and the token it quits itself by as the test
  ends; an app launched any other way is ended by force, with a
  warning, after ten seconds. Its fields set the state a test starts
  from; a new one needs a `PRACTICEKIT_UI_TEST_*` hook in
  `App/Sources/Testing/`. `relaunch()` restarts the app within a test;
  never end it yourself. It always shows scroll bars, as CI's runners
  do, whatever this Mac's setting or mouse: each takes width from what
  it lays out, so a layout that fits only beside overlay scroll bars
  would pass here and fail there.
- A test starts from seeded state, not from clicks: a click costs most
  of a second, so what several tests set up before their flow begins
  (people added, the click's tempo) is a `FixtureLibrary` field
  (`people`, `clickBPM`). Its hook makes the state through the app's
  own call, as the person's action does (`PeopleModel.add`, the Add
  buttons'; `MetronomeSettings.chooseTempo`, the Metronome window's
  slider's and Tap Tempo's), so it is one the app reaches
  itself. The flow it skips keeps one test that clicks through it, and
  that test's doc comment says it is the flow's test
  (`ClickUITests.testFasterSlowerAndTheMetronomeWindow`).
- A suite is a `UITestCase`: a test stops at its first failure, a test
  that failed attaches a picture of each of the app's windows (XCTest's
  own screenshots are off, as they cost most of a second a test), and
  the app quits itself, as XCTest takes two seconds to end it. Before
  each test it connects the test runner to the window server, without
  which a fresh runner crashed on its first picture or key, so a suite's
  own `setUp` calls `super.setUp()` first. Its `setUp`, `tearDown` and
  tests stay synchronous: after a failure, an `async` one ends the test
  runner, and CI's retry of the test never runs (SwiftLint's
  `no_async_ui_test`).
- Wait with `Waits.swift`, never `waitForExistence`, a predicate
  expectation or a sleep (SwiftLint's `no_xctest_wait` refuses XCTest's
  waits): XCTest's first look comes a second in; these look at once,
  then ten times a second for a second, then twice a second. Each
  returns whether it held, for the test to assert
  (`XCTAssertTrue(play.appears(within: 5))`), and one that timed out
  says in the report what it waited for.
  - For an element to come: `appears(within:)`; to go:
    `disappears(within:)`; to reach a state:
    `satisfies(within:) { $0.isEnabled }`; for anything else:
    `eventually(within:for:_:)`. For either of two screens:
    `firstToAppear(_:or:within:)`; a toggle, which is a switch or a
    checkbox by where it sits: `toggle(named:)`.
  - A wait for something already on screen returns at once. After an
    action, wait for what the action changes, the state the next step
    needs, never for something that showed before it.
  - That something doesn't come: wait for what settles it (what shows
    instead, or the screen it would have come on), then look once,
    `XCTAssertFalse(x.exists)`. When nothing the app shows settles it,
    watch it for the time it would take to come,
    `staysAway(for:since:)`: a stopped minute until it would have ended,
    plus the few seconds a loaded runner runs late. That something isn't
    dropped: `stays(for:)`, past the time it would go. For a state that
    reads more than whether it exists (a hidden sidebar's outline stays
    in the tree, out of reach), `keeps(for:since:_:)` with the state.
    These three are the only waits meant to run to their end; a positive
    wait expected to fail would log "it didn't come" on a passing run.
  - Sleep only for time a test needs to pass (a take long enough to keep,
    taps half a second apart), and say so on the line above.
- Click a control only once the screen has settled around it: a line
  that arrives late moves what is below it, and the click lands where
  the control was. A screen keeps the place of a line that comes late
  from the start, as the player's key line does (`KeyLine`).
- Scroll a control out of sight into it before clicking, as a person
  would (`ColdRunUITests.scroll(_:toShow:)`, `keyControl(_:in:)`), and
  before Play where the song plays as you click. XCTest scrolls a
  control it clicks itself, but judges sight by `isHittable`, which says
  yes to one the scroll clips, and on CI its scroll left the player's
  column where it was while the song played: the click landed on what
  covered the control, or failed. On CI's macOS 27.0.1 a switch the
  inspector had scrolled up under the window's toolbar was hittable, so
  XCTest clicked it there, and the toolbar took the click; 27.3 scrolls
  it back first (`ColdRunSetUpUITests`, 2026-12-29).
- A `LazyVGrid`'s tiles join the accessibility tree only once they're
  on screen: scroll the grid into sight before querying a tile
  (`ModesUITests.chordTile`), or the query finds nothing.
- A help tag shows only in the active app, and Apple's audit leaves the
  app inactive: call `app.activate()` after an audit, before hovering.
  On macOS 27.3 XCUI gives a `HelpTag` no label or value, so its words
  are unit tested where the package builds them (`ModeGuide.rungHelp`,
  `CardKey`), and a test checks that the hovered element's own tag
  comes up by where it shows (`showsHelpTag(of:saying:within:)`, in
  `Learn/LearnSteps.swift`): across the pointer, which `hover()` rests
  on the element's middle, just under it, or just over it where the
  screen's bottom edge has no room, as on CI's 1024-point display, where
  AppKit also moves a tag left from a right edge. Where XCUI reads a
  tag's words, the helper checks them too. About 15 seconds after
  launch AppKit connects the window's zoom button afresh to the process
  that draws its tiling menu, and a tag then waiting to show comes only
  once the pointer has left the window and come back (CI, 2026-12-31):
  where none came in AppKit's delay, the helper moves the pointer out of
  the window and back. Wait for a tag only through it. Move it to
  `Waits.swift` when a second feature needs it.
- Query by what a user perceives: accessibility labels, text, roles. Never by
  view hierarchy position.
- Match a text's words by `label == %@ OR value == %@`, as macOS gives
  them as either; a subscript (`staticTexts[words]`) matches too, up to
  128 characters. For a heading, which every title is (its style makes
  it one, *Type has three roles*, as `EmptyStateView`'s is), take the
  predicate query's `element(boundBy: 0)`, or use the subscript, never
  the query's `firstMatch`: there `firstMatch` never exists though the
  query's `count` is 1. The scale step's title, in no group of its own,
  showed it on CI (2026-12-22), as the empty state's had.
- A new screen arrives with a UI test that reaches it and audits it.
- Never assert on a state that lasts less than the wait: freeze it first
  (pause, stop, or step by key) and then read it. A clock reading that shows
  for one bar, or a sheet that closes itself, is missed on a slow runner.
- `just test-ui` runs them all, and `just test-ui-only <Suite>` the named
  suites, or `<Suite>/<test>` one test. They are the scheme's `UI` test
  plan (`TestPlans/UI.xctestplan`), never its default: ⌘U and the Xcode
  MCP's `RunAllTests` run the unit tests (root `CLAUDE.md`, *Working
  through Xcode*).
- **A run shows the app in the look it asks for**, whatever this Mac's:
  `PRACTICEKIT_UI_APPEARANCE=light` (or `dark`) and
  `PRACTICEKIT_UI_ACCENT=yellow` (or `graphite`), set for `just
  test-ui-only`, which passes them to the tests (`UITestLook`, by
  `FixtureLibrary.launch`). The appearance is everyone's preference, a
  launch argument `UITestPreferences` reads (`-appearance light`), as
  Settings › General sets it; the accent is AppKit's `AppleAccentColor`
  in the app's argument domain, for that launch alone, graphite's `-1`
  quoted as a property list's string, as a bare `-1` reads as another
  argument's name. Neither changes the Mac's own settings. Unset, a run
  takes the Mac's. A value the tests don't know fails each test, naming
  the ones they do. A look fails where the system draws the person's
  accent, which the app follows, as the HIG asks, and the filter keeps
  those failures, never leaving them out. These are known (2026-12-30);
  read a run's kept issues past them:
  - **Yellow, either appearance**: the sidebar's Journal and Theory and
    Cards rows, which read well (white at 14.9:1, the icon at 10.2:1 in
    Dark Mode) but which the picture can't measure, as each thin stroke
    of a yellow icon draws a solid run of a mix, more than three marks.
    The selected Today, white on the yellow highlight at 1.6:1, is left
    out, as the system's drawing of the accent the person chose (the
    selected row's label, above). The audit raises nothing for the
    canary's faint text on the selection there.

### When a UI test fails

- The run's *Show UI test failures* step prints each failure's reason,
  and the `ui-test-results-<shard>` artifact keeps the result bundle for
  a week: `gh run download <run> -n ui-test-results-<shard> -D
  tmp/ci-<run>`, then `xcrun xcresulttool export attachments --path
  <bundle> --output-path tmp/ci-<run>/attachments`. Its `manifest.json`
  names each file by test.
- "The window as the test failed: ", then the window's title, pictures
  each of the app's windows as the test failed. On CI only, when the
  app had no window left, "The screen as the test failed, with no
  window" pictures the runner's screen. An audit that failed names its element in an activity
  ("Audit issue … on element type …") and keeps XCTest's pictures of it.
- CI runs a failed test once more, straight after, in the same test
  runner, and a test whose app hung, as the hang sampler ends the app:
  one of those that failed there failed twice. A test that crashed the
  test runner, or ran past its time allowance, isn't retried, and failed
  once. One that passed only on its retry is named in a warning on the
  run, which keeps its bundle. Local runs never retry.
- A part that ends saying "the window server stopped answering" froze on
  its runner, and no test could reach the screen again; it stops within
  two minutes, and its result bundle is left unfinished, unreadable. The
  freezes of 2026-12-14 were the virtual machine's GPU driver: two of the
  window server's threads deadlocked in `AppleParavirtGPU`; the window
  server's spindump in `ui-hang-samples-<shard>-attempt-<n>` shows whether
  this one was too. When frozen parts are a run's only failures (`ci-gate`
  fails with them), the *Rerun frozen UI parts* workflow reruns its failed
  jobs on fresh runners by itself. It leaves the run for a person (`gh run
  rerun <run> --failed`, after reading the spindump) when it is a fork's
  run, or release-please's pull request's, which it never hears of
  (`rerun-frozen-parts.yml` says why); when it is the run's third attempt,
  however the first two were started; when something else failed beside
  the freeze; when the watchdog didn't catch the freeze, in a step it
  doesn't watch or as a part that ran to its time limit; and when the
  run's branch has a newer commit since, or is gone. Its own run says what
  it decided and why, except for a fork's run or a third attempt, where
  its `if:` skips it and it says nothing, and release-please's, for which
  it doesn't run at all. Where a nightly run's Thread Sanitizer job
  failed too, rerun the frozen parts' jobs alone (`gh run rerun <run>
  --job <id>`): that job is never rerun to green (`.claude/rules/ci-cd.md`).
- A crashed app, or test runner, leaves a crash report (`.ips`) in the
  bundle: read it first. A hung test leaves no picture of its window:
  the hang sampler ends the app, and
  `ui-hang-samples-<shard>-attempt-<n>` keeps where its threads were
  stuck and, on CI, a picture of the screen.
- Locally the bundle is the newest under
  `tmp/DerivedData.noindex/Logs/Test/`. Open only the pictures named
  above: XCTest's own (App Screenshot, Element Screenshot, UI Snapshot,
  Synthesized Event) show the whole screen, the person's.
