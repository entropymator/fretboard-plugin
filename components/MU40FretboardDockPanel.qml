import QtQuick 2.6
import MuseScore.Dock 1.0 as MUDock

MUDock.DockPanelView {
    id: dockPanelView

    property var root: null
    property var mscore: null
    property string panelObjectName: ""
    readonly property var fretboard: fretcomponent

    objectName: panelObjectName
    title: "Drum Kit Visualizer"

    height: fretcomponent.implicitHeight
    minimumHeight: root.horizontalPanelMinHeight
    maximumHeight: root.horizontalPanelMaxHeight

    groupName: root.horizontalPanelsGroup

    visible: false

    location: MUDock.Location.Bottom

    dropDestinations: root.horizontalPanelDropDestinations
    navigationSection: root.navigationPanelSec(dockPanelView.location)

    DrumKitComponent {
        id: fretcomponent
        anchors.fill: parent
        mscore: dockPanelView.mscore
    }
}
