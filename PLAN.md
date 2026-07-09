# Drum Kit Visualizer Plan

This project starts from the existing MuseScore Studio fretboard plugin and will be evolved into a docked drum-kit visualizer. The target experience is: choose a score track from a dropdown, then show which pieces of an Alesis Nitro Mesh-style drum kit are hit at each note or concurrent set of notes. Unsupported notes should appear on additional side equipment instead of being ignored.

## Current Starting Point

- `DrumKitVisualizer.qml` owns the MuseScore plugin metadata, MuseScore 4 dock-panel injection, and score-state polling.
- `components/DrumKitComponent.qml` owns the current drum kit UI, mapping, track selector, scanning, manual navigation, and playback highlighting.
- The MuseScore 4 dock panel is loaded from real QML support components under `components/`.
- The current plugin is selection-driven and already knows how to react to score changes.

Useful existing anchors:

- `DrumKitVisualizer.qml`: dock setup and update timer.
- `components/DrumKitComponent.qml`: drum kit rendering, note mapping, track scan state, and playback follow handling.
- `components/MU40DrumKitDockPanel.qml` and `components/MU44DrumKitDockPanel.qml`: title/object name/component embedding.

## Product Goal

Build a MuseScore Studio plugin that:

- Displays a drum kit rather than a fretboard.
- Lets the user choose a score track/part/staff from a dropdown.
- Reads the selected track over time.
- Groups simultaneous notes at the same tick into a single hit event.
- Highlights the appropriate drum kit pieces for each hit event.
- Sends unmapped or unsupported notes to a separate side area.
- Uses an Alesis Nitro Mesh-style layout as the visual kit model.

## Initial Kit Model

The first visual model should include:

- Kick / bass drum tower.
- Snare.
- Hi-hat.
- Tom 1.
- Tom 2.
- Tom 3 / floor tom.
- Crash cymbal.
- Ride cymbal.
- Side equipment for unsupported notes.

Later versions may split zones such as snare rim, hi-hat pedal/open/closed, ride bell, or crash choke if the MuseScore drum data gives us reliable distinctions.

## Architecture Direction

Gradually separate the current all-in-one component into smaller responsibilities:

- Plugin shell / dock wrapper.
- Track selector.
- Score drum reader.
- Drum note mapping.
- Drum kit visual component.
- Hit-event navigation state.

The first pass can keep filenames close to the existing structure to reduce risk. Renaming and cleanup should happen after the behavior is working.

## Implementation Phases

### Phase 1: Selected-Note Drum Visualization

Goal: prove the rendering and note mapping with the smallest behavior change.

- Keep the existing dock plugin shell.
- Replace or branch the fretboard grid with a simple drum-kit view.
- Read the current selected note/chord/range.
- Map selected notes to kit pieces.
- Highlight active kit pieces.
- Route unmapped notes to the side equipment.

Status: implemented, pending in-MuseScore verification.

Notes:

- Added the drum kit component and MuseScore 4 dock panel support files under `components/`.
- The plugin now highlights selected notes on a simple kit layout.
- Unsupported selected notes are shown in a side panel.
- Removed the original fretboard component and other legacy QML text files after the drum-kit direction stabilized.
- First in-MuseScore visual check confirmed the dock panel loads. Follow-up polish improved dark-mode label contrast and tightened the kit layout.

### Phase 2: Drum Mapping

Goal: make note-to-kit-piece behavior explicit and easy to adjust.

- Create a data-driven mapping table.
- Start with a default General MIDI-style percussion mapping unless we choose a better MuseScore-specific source.
- Add a stable fallback for unsupported notes.
- Preserve the original note pitch/name in unsupported display state.
- Keep rendering independent from pitch details.

Status: implemented, pending in-MuseScore mapping verification.

Notes:

- Added an expanded, data-driven pitch mapping for kit pieces and unsupported notes.
- The mapping covers the General MIDI percussion range from 35 through 81.
- Pitches matching Nitro-style physical kit pieces map to kick, snare, toms, hi-hat, crash, or ride.
- Auxiliary percussion and extra cymbal types route to `unsupported`.
- Unsupported notes now show readable names plus pitch numbers, for example `Cowbell (56)`.
- Loading the JavaScript mapping module caused a MuseScore crash.
- MuseScore still crashed with a separate QML mapping object.
- Flattened the mapping into the inline drum kit component using plain `switch` functions, keeping the Phase 1 component shape that loaded successfully.
- MuseScore plugin manager treated every top-level `.qml` support file as a plugin.
- MuseScore also scanned support `.qml` files inside `components/`, so the plugin now uses a single real `.qml` entry file: `DrumKitVisualizer.qml`.
- Former support components were temporarily moved to `legacy/*.qml.txt` during plugin-scanner debugging.
- A pure inline dock-panel recreation appeared floating over MuseScore instead of docking. Restored the original `DockPanelView` approach through `.qml.txt` support files.
- MuseScore logs showed the dock component was not ready, followed by null dereferences on `pluginDockPanel.visible` and `fretboard.mscore`. Added component load error logging, null guards, and passed the panel object name explicitly into the dock support component.
- Follow-up logs showed the plugin action dispatching but no UI and no plain `console.log()` output. Added `console.warn()` diagnostics plus a visible debug panel when the MuseScore 4 dock setup fails before creating a `fretboard` item.
- Logs then showed `Loader is not a type` in the MuseScore 4 dock support file. Added the missing `QtQuick 2.6` import to both MuseScore 4 dock support files.
- The installed plugin still reported `Loader is not a type`, so the dock support files were temporarily changed to avoid `Loader` entirely and create the drum kit component with `Qt.createComponent()`.
- Logs then showed MuseScore dock assertions when toggling the piano keyboard immediately after creating the custom dock panel. Moved the show/toggle sequence into a short timer so MuseScore can finish attaching the native dock widget first.
- Fixed repeated `Unable to assign [undefined] to QColor` warnings by avoiding `style.pieceTextColor` in the delegate and using a direct dark-mode color expression.
- MuseScore developer guidance clarified that Plugin Manager should only display QML files whose root object is `MuseScore`. Reverted active support files back to real `.qml` components under `components/`, with only `DrumKitVisualizer.qml` using a `MuseScore` root. This restores the original dock loading context instead of the problematic `.qml.txt` workaround.
- Current working state: `Drum Kit Visualizer` version `0.6.0` loads and docks correctly with real `.qml` support components. Plugin Manager still shows extra invalid entries for helper files with `version undefined`; this is accepted temporarily and will be handled later after the visualizer behavior is stable.
- The unused `legacy/` folder has been removed.
- The active MuseScore 4 dock panel wrappers were renamed from `MU40FretboardDockPanel.qml` / `MU44FretboardDockPanel.qml` to `MU40DrumKitDockPanel.qml` / `MU44DrumKitDockPanel.qml`, and active `fretboard`/`fretcomponent` identifiers were renamed to `drumKit`/`drumKitComponent`.
- The mapping still needs validation against MuseScore Studio drumset data and the user's preferred drum notation conventions.

### Phase 3: Track Dropdown

Goal: choose which score line should drive the visualizer.

- Discover available score parts/staves/tracks through the MuseScore plugin API.
- Populate a dropdown with readable labels.
- Store the selected target.
- Default to the current selection's staff/part when possible.
- Refresh the dropdown when the score changes.

Status: partially implemented, pending in-MuseScore validation.

Notes:

- Added a dropdown to the left-side drum kit panel.
- The selector attempts to discover score parts/staves via the MuseScore plugin API.
- If part/staff metadata is unavailable, it falls back to generic `Staff N` labels.
- If no score structure can be discovered, it falls back to `Current selection`.
- The selected target stores staff-level track bounds using MuseScore's conventional four-voices-per-staff track layout.
- Selection changes try to default the dropdown to the staff containing the selected note.
- The dropdown now provides the target used by the Phase 4 scan controls.

### Phase 4: Timeline Scanning

Goal: read all relevant notes from the selected track.

- Use a MuseScore cursor to scan the selected target.
- Collect notes by tick.
- Treat all notes at the same tick as one concurrent hit event.
- Convert each hit event into kit-piece state through the mapping table.
- Keep enough raw data to debug unsupported notes.

Status: partially implemented, pending in-MuseScore validation.

Notes:

- Added `Scan`, previous-hit, and next-hit controls below the track dropdown.
- `Scan` reads the selected staff target across its four MuseScore voice tracks.
- Notes are grouped by cursor tick so concurrent notes become one hit event.
- The current hit event is rendered through the existing drum-kit mapping.
- The UI shows hit index, total hit count, and tick value.
- First in-MuseScore validation confirmed scanning works: the plugin found hit events and displayed concurrent kit pieces for the first scanned tick.
- Track changes now trigger a fresh scan automatically.
- The scan status distinguishes `Not scanned`, scanned hits, and scanned-with-no-hits states.
- Scan results are cleared when switching scores to avoid stale hit counts.
- Scan now discovers supported extra GM cymbals in the selected track and adds them to the rendered kit for that scan only.
- The first dynamic cymbal set is `China` (pitch 52), `Ride Bell` (53), `Splash` (55), `Crash 2` (57), and `Ride 2` (59).
- Auxiliary percussion such as tambourine, cowbell, bongos, congas, blocks, and triangles remains unsupported and continues to show in the side panel.
- After the first test did not show a new cymbal, scan storage was changed to snapshot note pitches instead of retaining MuseScore `Note` wrapper objects, and targeted scan diagnostics were added to the MuseScore log.
- Follow-up logs showed `Scan` was scanning `Violin tracks 0-3` by default. Track option rebuilding now prefers a drum/percussion/kit-labeled track when no score selection points to a specific staff.
- This is a manual scan/navigation flow only; playback following remains Phase 5.

### Phase 5: Navigation And Sync

Goal: make the plugin useful while composing or inspecting a score.

- Add previous-hit and next-hit controls.
- Show the current hit event.
- Follow current score selection/cursor when possible.
- Investigate whether playback-position following is available and reliable in MuseScore Studio 4.

Status: partially implemented, pending validation with the custom MuseScore playback-position API.

Notes:

- Previous-hit and next-hit controls are available for stepping through the scanned hit list.
- The displayed hit jumps to the selected scanned event and shows its index and tick.
- In-MuseScore validation showed a synced plugin cursor remains at tick `0` during playback, so it cannot drive playback follow mode.
- Stock MuseScore's documented plugin limitations confirm plugins cannot read playback caret/cursor/position.
- Removed the temporary playback-follow diagnostics and experimental `MuseScore.Playback` probe to keep the plugin stable.
- The custom local MuseScore build now exposes `isPlaying`, `playbackPositionTick`, and `playbackPositionChanged()` on the plugin root object.
- The plugin now listens to `onPlaybackPositionChanged` and forwards the current playback tick into the drum kit component.
- The existing dock timer also polls `isPlaying` and `playbackPositionTick` as a fallback while playback is running.
- Playback follow auto-scans the selected track if needed, finds scanned hit events crossed by the current playback tick, and briefly highlights the matching drum kit piece or concurrent set of pieces.
- The normal selection polling path now pauses while playback is running so it does not overwrite playback highlights.
- Playback highlighting now uses scan-discovered cymbals too, so a scanned `China` cymbal can light up as a real kit piece instead of appearing in Unsupported.

### Phase 6: Visual Refinement

Goal: make the kit readable and pleasant to use in a dock panel.

- Render a recognizable Alesis Nitro Mesh-style layout.
- Add hit highlights/animation.
- Keep the layout usable in the bottom dock's constrained height.
- Make unsupported notes visible but visually secondary.
- Update plugin title, description, README, and screenshots.

Status: partially implemented.

Notes:

- The left-panel selected-notes kit-piece list is now clipped inside a scrollable area so it remains usable when the dock height is small.
- Cymbals now render as circles centered inside their layout slots, with doubled visual diameter, and the scan-added cymbal slots were tightened to avoid meaningful overlap.

### Phase 7: Compatibility And Cleanup

Goal: stabilize the project after the main behavior works.

- Decide whether MuseScore 3 compatibility is still required.
- Remove fretboard-specific editing code if the plugin is visualization-only.
- Finish removing any remaining fretboard terminology from historical docs and non-user-facing comments.
- Update metadata/category.
- Test on the target MuseScore Studio version.

Status: partially implemented.

## Open Questions

1. What should "track" mean in the UI: instrument/part, staff, or individual voice?
2. Should the plugin follow the current selection/cursor, navigate independently, or support both?
3. Is the plugin visualization-only, or should clicking kit pieces eventually edit/add drum notes?
4. Which MuseScore version should we target first?
5. Should kit zones be modeled separately in the first version?
6. How should unsupported notes be displayed: one side pad, a labeled list, or multiple auxiliary pads?
7. Should mapping follow General MIDI percussion, MuseScore drumset metadata, or a custom mapping?

## Recommended Next Step

Start with Phase 1 and Phase 2 together: selected notes should light up a simple drum kit, using a clear mapping table and an unsupported-note fallback. Once that feels right, add the track dropdown and timeline scanner.
