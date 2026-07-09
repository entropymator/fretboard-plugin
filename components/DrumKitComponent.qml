import QtQuick 2.6
import QtQuick.Controls 2.1
import QtQuick.Window 2.2
import MuseScore 3.0

Item {
    id: drumkit

    property var mscore: null
    property var score: null
    property var cursor: null
    property int cursorLastTick: -1
    property var activePieces: ({})
    property var unsupportedNotes: []
    property var trackOptions: []
    property int selectedTrackIndex: 0
    property var hitEvents: []
    property int currentHitIndex: -1
    property bool hasScannedTrack: false
    property bool followingPlayback: false
    property int lastPlaybackTick: -1
    property int playbackHighlightHoldMs: 160

    implicitWidth: 860
    implicitHeight: 230

    readonly property bool darkMode: Window.window ? Window.window.color.hsvValue < 0.5 : false

    QtObject {
        id: style

        readonly property color textColor: drumkit.darkMode ? "#EFF0F1" : "#303030"
        readonly property color mutedTextColor: drumkit.darkMode ? "#B8BDC2" : "#626970"
        readonly property color backgroundColor: drumkit.darkMode ? "#25282B" : "#ECEFF1"
        readonly property color panelColor: drumkit.darkMode ? "#303437" : "#FAFAFA"
        readonly property color padColor: drumkit.darkMode ? "#5F6973" : "#D7DEE5"
        readonly property color cymbalColor: drumkit.darkMode ? "#B48D30" : "#D8A72D"
        readonly property color pieceTextColor: drumkit.darkMode ? "#F7F8F9" : "#202326"
        readonly property color activeColor: "#E64545"
        readonly property color unsupportedColor: "#7B61FF"
        readonly property color strokeColor: drumkit.darkMode ? "#111315" : "#8B949E"
    }

    readonly property var baseKitPieces: [
        { pieceId: "crash", label: "Crash", x: 0.10, y: 0.07, w: 0.24, h: 0.17, cymbal: true },
        { pieceId: "hiHat", label: "Hi-hat", x: 0.04, y: 0.36, w: 0.22, h: 0.15, cymbal: true },
        { pieceId: "tom1", label: "Tom 1", x: 0.34, y: 0.24, w: 0.17, h: 0.22, cymbal: false },
        { pieceId: "tom2", label: "Tom 2", x: 0.53, y: 0.24, w: 0.17, h: 0.22, cymbal: false },
        { pieceId: "ride", label: "Ride", x: 0.70, y: 0.07, w: 0.24, h: 0.17, cymbal: true },
        { pieceId: "snare", label: "Snare", x: 0.25, y: 0.60, w: 0.20, h: 0.24, cymbal: false },
        { pieceId: "kick", label: "Kick", x: 0.48, y: 0.65, w: 0.16, h: 0.27, cymbal: false },
        { pieceId: "tom3", label: "Tom 3", x: 0.67, y: 0.58, w: 0.20, h: 0.25, cymbal: false }
    ]
    property var dynamicKitPieces: []
    property var kitPieces: baseKitPieces

    Timer {
        id: playbackHighlightTimer
        interval: drumkit.playbackHighlightHoldMs
        repeat: false
        onTriggered: {
            if (drumkit.followingPlayback) {
                drumkit.setDisplayedNotes([]);
            }
        }
    }

    function findSegment(e) {
        while (e && e.type != Element.SEGMENT) {
            e = e.parent;
        }
        return e;
    }

    function debugLog(message) {
        console.warn("Drum Kit Visualizer:", message);
    }

    function findSelectedChord() {
        if (!score || !cursor || !cursor.element) {
            return null;
        }

        var selectedElements = score.selection.elements;
        for (var i = 0; i < selectedElements.length; ++i) {
            var e = selectedElements[i];
            if (e.type == Element.NOTE) {
                var chord = e.parent;
                var seg = findSegment(chord);

                if (!seg) {
                    return null;
                }

                var realChord = seg.elementAt(chord.track);
                if (realChord && realChord.type == Element.CHORD && chord.is(realChord)) {
                    return chord;
                }
            }
        }

        return null;
    }

    function safeLength(value) {
        if (!value || typeof value.length === "undefined") {
            return 0;
        }

        return value.length;
    }

    function getPartName(part, index) {
        if (!part) {
            return "Part " + (index + 1);
        }

        var candidates = ["partName", "longName", "shortName", "instrumentId"];
        for (var i = 0; i < candidates.length; ++i) {
            var value = part[candidates[i]];
            if (value) {
                return "" + value;
            }
        }

        return "Part " + (index + 1);
    }

    function getScoreStaffCount() {
        if (!score) {
            return 0;
        }

        if (typeof score.nstaves !== "undefined") {
            return score.nstaves;
        }

        if (score.staves && typeof score.staves.length !== "undefined") {
            return score.staves.length;
        }

        return 0;
    }

    function addTrackOption(options, label, partIndex, staffIndex) {
        options.push({
            label: label,
            partIndex: partIndex,
            staffIndex: staffIndex,
            startTrack: staffIndex >= 0 ? staffIndex * 4 : -1,
            endTrack: staffIndex >= 0 ? staffIndex * 4 + 3 : -1
        });
    }

    function isDrumTrackLabel(label) {
        var normalized = ("" + label).toLowerCase();
        return normalized.indexOf("drum") >= 0
            || normalized.indexOf("percussion") >= 0
            || normalized.indexOf("kit") >= 0;
    }

    function preferredTrackIndex(options) {
        for (var i = 0; i < options.length; ++i) {
            if (isDrumTrackLabel(options[i].label)) {
                return i;
            }
        }

        return options.length > 0 ? 0 : -1;
    }

    function selectedTrackOption() {
        if (selectedTrackIndex < 0 || selectedTrackIndex >= trackOptions.length) {
            return null;
        }

        return trackOptions[selectedTrackIndex];
    }

    function rebuildTrackOptions() {
        if (!score) {
            trackOptions = [];
            selectedTrackIndex = 0;
            return;
        }

        var options = [];
        var parts = score.parts;

        if (parts && typeof parts.length !== "undefined") {
            var staffIndex = 0;
            for (var i = 0; i < parts.length; ++i) {
                var part = parts[i];
                var partName = getPartName(part, i);
                var partStaves = part ? part.staves : null;
                var partStaffCount = safeLength(partStaves);

                if (partStaffCount > 0) {
                    for (var s = 0; s < partStaffCount; ++s) {
                        var label = partStaffCount > 1
                            ? partName + " Staff " + (s + 1)
                            : partName;
                        addTrackOption(options, label, i, staffIndex);
                        ++staffIndex;
                    }
                } else {
                    addTrackOption(options, partName, i, staffIndex);
                    ++staffIndex;
                }
            }
        }

        if (options.length == 0) {
            var staffCount = getScoreStaffCount();
            for (var staff = 0; staff < staffCount; ++staff) {
                addTrackOption(options, "Staff " + (staff + 1), -1, staff);
            }
        }

        if (options.length == 0) {
            addTrackOption(options, "Current selection", -1, -1);
        }

        var selectedIndexWasValid = selectedTrackIndex >= 0 && selectedTrackIndex < options.length;
        var preferredIndex = preferredTrackIndex(options);
        var shouldPreferDrums = preferredIndex > 0
            && (!selectedIndexWasValid || (selectedTrackIndex == 0 && !isDrumTrackLabel(options[0].label)));

        trackOptions = options;
        if (!selectedIndexWasValid || shouldPreferDrums) {
            selectedTrackIndex = preferredIndex;
        }

        if (!selectCurrentSelectionTrack() && (!selectedIndexWasValid || shouldPreferDrums)) {
            selectedTrackIndex = preferredTrackIndex(trackOptions);
        }
    }

    function getElementTrack(element) {
        if (!element) {
            return -1;
        }

        if (typeof element.track !== "undefined") {
            return element.track;
        }

        if (element.parent && typeof element.parent.track !== "undefined") {
            return element.parent.track;
        }

        return -1;
    }

    function selectCurrentSelectionTrack() {
        if (!score || trackOptions.length == 0) {
            return false;
        }

        var selectedElements = score.selection.elements;
        for (var i = 0; i < selectedElements.length; ++i) {
            var track = getElementTrack(selectedElements[i]);
            if (track < 0) {
                continue;
            }

            var staffIndex = Math.floor(track / 4);
            for (var j = 0; j < trackOptions.length; ++j) {
                if (trackOptions[j].staffIndex == staffIndex) {
                    selectedTrackIndex = j;
                    return true;
                }
            }
        }

        return false;
    }

    function refreshKitPieces() {
        kitPieces = baseKitPieces.concat(dynamicKitPieces);
    }

    function clearDynamicKitPieces() {
        dynamicKitPieces = [];
        refreshKitPieces();
    }

    function dynamicPieceIdForPitch(pitch) {
        return "dynamic_" + pitch;
    }

    function isDynamicCymbalPitch(pitch) {
        switch (pitch) {
        case 52:
        case 53:
        case 55:
        case 57:
        case 59:
            return true;
        default:
            return false;
        }
    }

    function hasDynamicPieceForPitch(pitch) {
        var pieceId = dynamicPieceIdForPitch(pitch);
        for (var i = 0; i < dynamicKitPieces.length; ++i) {
            if (dynamicKitPieces[i].pieceId == pieceId) {
                return true;
            }
        }

        return false;
    }

    function dynamicCymbalLabel(pitch) {
        switch (pitch) {
        case 52: return "China";
        case 53: return "Ride Bell";
        case 55: return "Splash";
        case 57: return "Crash 2";
        case 59: return "Ride 2";
        default: return getPitchName(pitch);
        }
    }

    function dynamicCymbalLayout(pitch, fallbackIndex) {
        switch (pitch) {
        case 52:
            return { x: 0.36, y: 0.04, w: 0.13, h: 0.13 };
        case 53:
            return { x: 0.62, y: 0.05, w: 0.08, h: 0.12 };
        case 55:
            return { x: 0.51, y: 0.04, w: 0.11, h: 0.11 };
        case 57:
            return { x: 0.22, y: 0.26, w: 0.12, h: 0.12 };
        case 59:
            return { x: 0.78, y: 0.26, w: 0.13, h: 0.13 };
        default:
            return { x: 0.30 + fallbackIndex * 0.13, y: 0.05, w: 0.11, h: 0.11 };
        }
    }

    function makeDynamicCymbalPiece(pitch, index) {
        var layout = dynamicCymbalLayout(pitch, index);
        return {
            pieceId: dynamicPieceIdForPitch(pitch),
            label: dynamicCymbalLabel(pitch),
            x: layout.x,
            y: layout.y,
            w: layout.w,
            h: layout.h,
            cymbal: true,
            dynamic: true,
            pitch: pitch
        };
    }

    function discoverDynamicKitPieces(events) {
        var seen = {};
        var pitches = [];

        for (var i = 0; i < events.length; ++i) {
            var notes = events[i].notes;
            for (var n = 0; n < notes.length; ++n) {
                var pitch = notes[n].pitch;
                if (isDynamicCymbalPitch(pitch) && !seen[pitch]) {
                    seen[pitch] = true;
                    pitches.push(pitch);
                }
            }
        }

        pitches.sort(function(a, b) { return a - b; });

        var pieces = [];
        for (var p = 0; p < pitches.length; ++p) {
            pieces.push(makeDynamicCymbalPiece(pitches[p], p));
        }

        dynamicKitPieces = pieces;
        refreshKitPieces();
        debugLog("scan discovered dynamic cymbals: " + (pieces.length == 0 ? "none" : pitches.join(", ")));
    }

    function summarizeEventPitches(events) {
        var seen = {};
        var pitches = [];

        for (var i = 0; i < events.length; ++i) {
            var notes = events[i].notes;
            for (var n = 0; n < notes.length; ++n) {
                var pitch = notes[n].pitch;
                if (!seen[pitch]) {
                    seen[pitch] = true;
                    pitches.push(pitch);
                }
            }
        }

        pitches.sort(function(a, b) { return a - b; });
        return pitches.join(", ");
    }

    function mapPitchToPiece(pitch) {
        if (hasDynamicPieceForPitch(pitch)) {
            return dynamicPieceIdForPitch(pitch);
        }

        switch (pitch) {
        case 35:
        case 36:
            return "kick";
        case 37:
        case 38:
        case 40:
            return "snare";
        case 41:
        case 43:
            return "tom3";
        case 45:
        case 47:
            return "tom2";
        case 48:
        case 50:
            return "tom1";
        case 42:
        case 44:
        case 46:
            return "hiHat";
        case 49:
            return "crash";
        case 51:
            return "ride";
        default:
            return "unsupported";
        }
    }

    function getPitchName(pitch) {
        switch (pitch) {
        case 35: return "Acoustic Bass Drum";
        case 36: return "Bass Drum 1";
        case 37: return "Side Stick";
        case 38: return "Acoustic Snare";
        case 39: return "Hand Clap";
        case 40: return "Electric Snare";
        case 41: return "Low Floor Tom";
        case 42: return "Closed Hi-hat";
        case 43: return "High Floor Tom";
        case 44: return "Pedal Hi-hat";
        case 45: return "Low Tom";
        case 46: return "Open Hi-hat";
        case 47: return "Low-mid Tom";
        case 48: return "High-mid Tom";
        case 49: return "Crash Cymbal 1";
        case 50: return "High Tom";
        case 51: return "Ride Cymbal 1";
        case 52: return "Chinese Cymbal";
        case 53: return "Ride Bell";
        case 54: return "Tambourine";
        case 55: return "Splash Cymbal";
        case 56: return "Cowbell";
        case 57: return "Crash Cymbal 2";
        case 58: return "Vibraslap";
        case 59: return "Ride Cymbal 2";
        case 60: return "High Bongo";
        case 61: return "Low Bongo";
        case 62: return "Mute High Conga";
        case 63: return "Open High Conga";
        case 64: return "Low Conga";
        case 65: return "High Timbale";
        case 66: return "Low Timbale";
        case 67: return "High Agogo";
        case 68: return "Low Agogo";
        case 69: return "Cabasa";
        case 70: return "Maracas";
        case 71: return "Short Whistle";
        case 72: return "Long Whistle";
        case 73: return "Short Guiro";
        case 74: return "Long Guiro";
        case 75: return "Claves";
        case 76: return "High Wood Block";
        case 77: return "Low Wood Block";
        case 78: return "Mute Cuica";
        case 79: return "Open Cuica";
        case 80: return "Mute Triangle";
        case 81: return "Open Triangle";
        default: return "Unmapped pitch";
        }
    }

    function describeNote(note) {
        if (!note) {
            return "";
        }

        return getPitchName(note.pitch) + " (" + note.pitch + ")";
    }

    function setDisplayedNotes(notes) {
        var pieces = {};
        var unsupported = [];

        for (var i = 0; i < notes.length; ++i) {
            var note = notes[i];
            var piece = mapPitchToPiece(note.pitch);

            if (piece == "unsupported") {
                unsupported.push(describeNote(note));
            } else {
                pieces[piece] = true;
            }
        }

        activePieces = pieces;
        unsupportedNotes = unsupported;
    }

    function makeHitEvent(tick, notes) {
        return {
            tick: tick,
            notes: notes
        };
    }

    function collectTrackNotes(track, groupedNotes) {
        var scanCursor = score.newCursor();
        scanCursor.track = track;
        scanCursor.rewind(Cursor.SCORE_START);

        while (scanCursor.segment) {
            var element = scanCursor.element;
            if (element && element.type == Element.CHORD) {
                var tick = scanCursor.tick;
                var key = "" + tick;

                if (!groupedNotes[key]) {
                    groupedNotes[key] = {
                        tick: tick,
                        notes: []
                    };
                }

                var chordNotes = element.notes;
                for (var i = 0; i < chordNotes.length; ++i) {
                    groupedNotes[key].notes.push({
                        pitch: chordNotes[i].pitch
                    });
                }
            }

            scanCursor.next();
        }
    }

    function scanSelectedTrackEvents() {
        updateCurrentScore();

        if (!score) {
            hitEvents = [];
            currentHitIndex = -1;
            hasScannedTrack = false;
            clearDynamicKitPieces();
            resetPlaybackFollow();
            setDisplayedNotes([]);
            return;
        }

        var option = selectedTrackOption();
        if (!option || option.startTrack < 0 || option.endTrack < option.startTrack) {
            hitEvents = [];
            currentHitIndex = -1;
            hasScannedTrack = false;
            clearDynamicKitPieces();
            resetPlaybackFollow();
            updateSelection();
            return;
        }

        var groupedNotes = {};
        for (var track = option.startTrack; track <= option.endTrack; ++track) {
            collectTrackNotes(track, groupedNotes);
        }

        var ticks = [];
        for (var key in groupedNotes) {
            if (groupedNotes.hasOwnProperty(key)) {
                ticks.push(groupedNotes[key].tick);
            }
        }

        ticks.sort(function(a, b) { return a - b; });

        var events = [];
        for (var i = 0; i < ticks.length; ++i) {
            var group = groupedNotes["" + ticks[i]];
            events.push(makeHitEvent(group.tick, group.notes));
        }

        debugLog("scan selected track: " + option.label + " tracks " + option.startTrack + "-" + option.endTrack + ", hits " + events.length);
        debugLog("scan unique pitches: " + summarizeEventPitches(events));
        discoverDynamicKitPieces(events);
        hitEvents = events;
        currentHitIndex = hitEvents.length > 0 ? 0 : -1;
        hasScannedTrack = true;
        showCurrentHitEvent();
    }

    function showCurrentHitEvent() {
        if (currentHitIndex < 0 || currentHitIndex >= hitEvents.length) {
            setDisplayedNotes([]);
            return;
        }

        setDisplayedNotes(hitEvents[currentHitIndex].notes);
    }

    function previousHitEvent() {
        if (hitEvents.length == 0) {
            return;
        }

        currentHitIndex = Math.max(0, currentHitIndex - 1);
        showCurrentHitEvent();
    }

    function nextHitEvent() {
        if (hitEvents.length == 0) {
            return;
        }

        currentHitIndex = Math.min(hitEvents.length - 1, currentHitIndex + 1);
        showCurrentHitEvent();
    }

    function resetPlaybackFollow() {
        followingPlayback = false;
        lastPlaybackTick = -1;
        playbackHighlightTimer.stop();
    }

    function hitIndexForPlaybackRange(fromTick, toTick) {
        if (hitEvents.length == 0 || toTick < 0) {
            return -1;
        }

        var low = 0;
        var high = hitEvents.length - 1;
        var result = -1;

        while (low <= high) {
            var mid = Math.floor((low + high) / 2);
            var tick = hitEvents[mid].tick;

            if (tick <= toTick) {
                if (fromTick < 0 || tick > fromTick) {
                    result = mid;
                }
                low = mid + 1;
            } else {
                high = mid - 1;
            }
        }

        return result;
    }

    function handlePlaybackPositionChanged(isPlaying, playbackTick) {
        updateCurrentScore();

        if (!isPlaying) {
            resetPlaybackFollow();
            updateSelection();
            return;
        }

        followingPlayback = true;

        if (!hasScannedTrack) {
            scanSelectedTrackEvents();
        }

        if (hitEvents.length == 0) {
            lastPlaybackTick = playbackTick;
            return;
        }

        var fromTick = playbackTick < lastPlaybackTick ? -1 : lastPlaybackTick;
        var hitIndex = hitIndexForPlaybackRange(fromTick, playbackTick);
        lastPlaybackTick = playbackTick;

        if (hitIndex < 0) {
            return;
        }

        currentHitIndex = hitIndex;
        showCurrentHitEvent();
        playbackHighlightTimer.restart();
    }

    function updateSelection() {
        if (!score) {
            setDisplayedNotes([]);
            return;
        }

        var selectedElements = score.selection.elements;
        var notes = [];

        for (var i = 0; i < selectedElements.length; ++i) {
            var e = selectedElements[i];
            if (e.type == Element.NOTE) {
                notes.push(e);
            }
        }

        if (notes.length == 0) {
            var chord = findSelectedChord();
            notes = chord ? chord.notes : [];
        }

        setDisplayedNotes(notes);
        selectCurrentSelectionTrack();
        cursorLastTick = cursor ? cursor.tick : -1;
    }

    function updateCurrentScore() {
        if (mscore && mscore.curScore && (!score || !mscore.curScore.is(score))) {
            score = mscore.curScore;
            cursor = score.newCursor();
            selectedTrackIndex = 0;
            hitEvents = [];
            currentHitIndex = -1;
            hasScannedTrack = false;
            clearDynamicKitPieces();
            resetPlaybackFollow();
            rebuildTrackOptions();
            if (typeof cursor.inputStateMode !== "undefined") {
                cursor.inputStateMode = Cursor.INPUT_STATE_SYNC_WITH_SCORE;
            } else {
                mscore.cmd("escape");
                cursor = score.newCursor();
            }
        } else if (score && mscore && !mscore.curScore) {
            score = null;
            cursor = null;
            cursorLastTick = -1;
            trackOptions = [];
            selectedTrackIndex = 0;
            hitEvents = [];
            currentHitIndex = -1;
            hasScannedTrack = false;
            clearDynamicKitPieces();
            resetPlaybackFollow();
            setDisplayedNotes([]);
        }
    }

    function updateState(selectionChanged) {
        updateCurrentScore();

        if (!cursor) {
            return;
        }

        if (mscore && typeof mscore.isPlaying !== "undefined") {
            if (mscore.isPlaying) {
                handlePlaybackPositionChanged(true, mscore.playbackPositionTick);
                return;
            }

            if (followingPlayback) {
                resetPlaybackFollow();
                updateSelection();
                return;
            }
        }

        if (selectionChanged || cursor.tick != cursorLastTick) {
            updateSelection();
        }
    }

    function onRun() {
        updateCurrentScore();
        rebuildTrackOptions();
        updateSelection();
    }

    function isPieceActive(pieceId) {
        return activePieces[pieceId] === true;
    }

    Rectangle {
        anchors.fill: parent
        color: style.backgroundColor

        Row {
            anchors.fill: parent
            anchors.margins: 10
            spacing: 12

            Rectangle {
                id: statusPanel
                width: 185
                height: parent.height
                radius: 6
                color: style.panelColor
                border.color: style.strokeColor

                Column {
                    anchors.fill: parent
                    anchors.margins: 10
                    spacing: 8

                    Text {
                        width: parent.width
                        text: "Drum Kit"
                        color: style.textColor
                        font.pixelSize: 18
                        font.bold: true
                    }

                    ComboBox {
                        id: trackComboBox
                        width: parent.width
                        height: 30
                        model: trackOptions
                        textRole: "label"
                        currentIndex: selectedTrackIndex
                        onActivated: {
                            selectedTrackIndex = index;
                            scanSelectedTrackEvents();
                        }

                        background: Rectangle {
                            color: drumkit.darkMode ? "#1F2225" : "#FFFFFF"
                            border.color: style.strokeColor
                            radius: 4
                        }

                        contentItem: Text {
                            leftPadding: 8
                            rightPadding: 8
                            text: trackOptions.length > 0 && selectedTrackIndex >= 0 && selectedTrackIndex < trackOptions.length
                                ? trackOptions[selectedTrackIndex].label
                                : ""
                            color: style.textColor
                            verticalAlignment: Text.AlignVCenter
                            elide: Text.ElideRight
                            font.pixelSize: 12
                        }

                        delegate: ItemDelegate {
                            width: trackComboBox.width
                            height: 28

                            background: Rectangle {
                                color: highlighted
                                    ? style.activeColor
                                    : (drumkit.darkMode ? "#303437" : "#FFFFFF")
                            }

                            contentItem: Text {
                                text: modelData.label
                                color: highlighted ? "white" : style.textColor
                                verticalAlignment: Text.AlignVCenter
                                elide: Text.ElideRight
                                font.pixelSize: 12
                            }
                        }
                    }

                    Row {
                        width: parent.width
                        height: 26
                        spacing: 4

                        ToolButton {
                            id: previousHitButton
                            width: 32
                            height: parent.height
                            enabled: hitEvents.length > 0 && currentHitIndex > 0
                            onClicked: previousHitEvent()

                            contentItem: Text {
                                text: "<"
                                color: previousHitButton.enabled ? style.textColor : style.mutedTextColor
                                horizontalAlignment: Text.AlignHCenter
                                verticalAlignment: Text.AlignVCenter
                            }
                        }

                        ToolButton {
                            width: parent.width - previousHitButton.width - nextHitButton.width - 8
                            height: parent.height
                            onClicked: scanSelectedTrackEvents()

                            contentItem: Text {
                                text: "Scan"
                                color: style.textColor
                                horizontalAlignment: Text.AlignHCenter
                                verticalAlignment: Text.AlignVCenter
                                font.pixelSize: 12
                            }
                        }

                        ToolButton {
                            id: nextHitButton
                            width: 32
                            height: parent.height
                            enabled: hitEvents.length > 0 && currentHitIndex + 1 < hitEvents.length
                            onClicked: nextHitEvent()

                            contentItem: Text {
                                text: ">"
                                color: nextHitButton.enabled ? style.textColor : style.mutedTextColor
                                horizontalAlignment: Text.AlignHCenter
                                verticalAlignment: Text.AlignVCenter
                            }
                        }
                    }

                    Text {
                        width: parent.width
                        text: !hasScannedTrack
                            ? "Not scanned"
                            : followingPlayback
                            ? "Playing tick " + lastPlaybackTick
                            : hitEvents.length > 0
                            ? "Hit " + (currentHitIndex + 1) + " of " + hitEvents.length + " / tick " + hitEvents[currentHitIndex].tick
                                + (dynamicKitPieces.length > 0 ? " / +" + dynamicKitPieces.length + " cymbals" : "")
                            : "No scanned hits"
                        color: style.mutedTextColor
                        font.pixelSize: 11
                        elide: Text.ElideRight
                    }

                    Text {
                        width: parent.width
                        text: "Selected notes"
                        color: style.mutedTextColor
                        font.pixelSize: 12
                    }

                    Flickable {
                        width: parent.width
                        height: Math.max(36, parent.height - y)
                        contentWidth: width
                        contentHeight: selectedNotesColumn.height
                        clip: true
                        boundsBehavior: Flickable.StopAtBounds

                        Column {
                            id: selectedNotesColumn
                            width: parent.width
                            spacing: 4

                            Repeater {
                                model: kitPieces

                                delegate: Text {
                                    width: parent.width
                                    text: (drumkit.isPieceActive(modelData.pieceId) ? "* " : "  ") + modelData.label
                                    color: drumkit.isPieceActive(modelData.pieceId) ? style.activeColor : "white"
                                    font.pixelSize: 12
                                    elide: Text.ElideRight
                                }
                            }
                        }
                    }
                }
            }

            Item {
                id: kitArea
                width: Math.max(420, parent.width - statusPanel.width - unsupportedPanel.width - 24)
                height: parent.height

                Repeater {
                    model: kitPieces

                    delegate: Rectangle {
                        property real slotX: modelData.x * kitArea.width
                        property real slotY: modelData.y * kitArea.height
                        property real slotWidth: modelData.w * kitArea.width
                        property real slotHeight: modelData.h * kitArea.height
                        property real cymbalSize: Math.min(slotWidth, slotHeight) * 2

                        x: modelData.cymbal ? slotX + (slotWidth - cymbalSize) / 2 : slotX
                        y: modelData.cymbal ? slotY + (slotHeight - cymbalSize) / 2 : slotY
                        width: modelData.cymbal ? cymbalSize : slotWidth
                        height: modelData.cymbal ? cymbalSize : slotHeight
                        radius: modelData.cymbal ? width / 2 : 10
                        color: drumkit.isPieceActive(modelData.pieceId)
                            ? style.activeColor
                            : (modelData.cymbal ? style.cymbalColor : style.padColor)
                        border.color: style.strokeColor
                        border.width: drumkit.isPieceActive(modelData.pieceId) ? 3 : 1

                        Behavior on color {
                            ColorAnimation { duration: 90 }
                        }

                        Text {
                            anchors.centerIn: parent
                            width: parent.width - 10
                            text: modelData.label
                            color: drumkit.isPieceActive(modelData.pieceId) ? "white" : (drumkit.darkMode ? "#F7F8F9" : "#202326")
                            horizontalAlignment: Text.AlignHCenter
                            verticalAlignment: Text.AlignVCenter
                            font.pixelSize: 13
                            font.bold: drumkit.isPieceActive(modelData.pieceId)
                            fontSizeMode: Text.Fit
                            minimumPixelSize: 9
                        }
                    }
                }
            }

            Rectangle {
                id: unsupportedPanel
                width: 170
                height: parent.height
                radius: 6
                color: style.panelColor
                border.color: unsupportedNotes.length > 0 ? style.unsupportedColor : style.strokeColor
                border.width: unsupportedNotes.length > 0 ? 2 : 1

                Column {
                    anchors.fill: parent
                    anchors.margins: 10
                    spacing: 8

                    Text {
                        width: parent.width
                        text: "Unsupported"
                        color: unsupportedNotes.length > 0 ? style.unsupportedColor : style.textColor
                        font.pixelSize: 16
                        font.bold: true
                    }

                    Text {
                        visible: unsupportedNotes.length == 0
                        width: parent.width
                        text: "No unsupported selected notes"
                        color: style.mutedTextColor
                        wrapMode: Text.WordWrap
                        font.pixelSize: 12
                    }

                    Repeater {
                        model: unsupportedNotes

                        delegate: Rectangle {
                            width: parent.width
                            height: 24
                            radius: 4
                            color: style.unsupportedColor

                            Text {
                                anchors.fill: parent
                                anchors.margins: 4
                                text: modelData
                                color: "white"
                                verticalAlignment: Text.AlignVCenter
                                elide: Text.ElideRight
                                font.pixelSize: 12
                            }
                        }
                    }
                }
            }
        }
    }
}
