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

    readonly property var kitPieces: [
        { pieceId: "crash", label: "Crash", x: 0.10, y: 0.07, w: 0.24, h: 0.17, cymbal: true },
        { pieceId: "hiHat", label: "Hi-hat", x: 0.04, y: 0.36, w: 0.22, h: 0.15, cymbal: true },
        { pieceId: "tom1", label: "Tom 1", x: 0.34, y: 0.24, w: 0.17, h: 0.22, cymbal: false },
        { pieceId: "tom2", label: "Tom 2", x: 0.53, y: 0.24, w: 0.17, h: 0.22, cymbal: false },
        { pieceId: "ride", label: "Ride", x: 0.70, y: 0.07, w: 0.24, h: 0.17, cymbal: true },
        { pieceId: "snare", label: "Snare", x: 0.25, y: 0.60, w: 0.20, h: 0.24, cymbal: false },
        { pieceId: "kick", label: "Kick", x: 0.48, y: 0.65, w: 0.16, h: 0.27, cymbal: false },
        { pieceId: "tom3", label: "Tom 3", x: 0.67, y: 0.58, w: 0.20, h: 0.25, cymbal: false }
    ]

    function findSegment(e) {
        while (e && e.type != Element.SEGMENT) {
            e = e.parent;
        }
        return e;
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

    function mapPitchToPiece(pitch) {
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
        case 57:
            return "crash";
        case 51:
        case 53:
        case 59:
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
        cursorLastTick = cursor ? cursor.tick : -1;
    }

    function updateCurrentScore() {
        if (mscore && mscore.curScore && (!score || !mscore.curScore.is(score))) {
            score = mscore.curScore;
            cursor = score.newCursor();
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
            setDisplayedNotes([]);
        }
    }

    function updateState(selectionChanged) {
        updateCurrentScore();

        if (!cursor) {
            return;
        }

        if (selectionChanged || cursor.tick != cursorLastTick) {
            updateSelection();
        }
    }

    function onRun() {
        updateCurrentScore();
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

                    Text {
                        width: parent.width
                        text: "Selected notes"
                        color: style.mutedTextColor
                        font.pixelSize: 12
                    }

                    Repeater {
                        model: kitPieces

                        delegate: Text {
                            width: parent.width
                            text: (drumkit.isPieceActive(modelData.pieceId) ? "* " : "  ") + modelData.label
                            color: drumkit.isPieceActive(modelData.pieceId) ? style.activeColor : style.mutedTextColor
                            font.pixelSize: 12
                            elide: Text.ElideRight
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
                        x: modelData.x * kitArea.width
                        y: modelData.y * kitArea.height
                        width: modelData.w * kitArea.width
                        height: modelData.h * kitArea.height
                        radius: modelData.cymbal ? Math.min(width, height) / 2 : 10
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
