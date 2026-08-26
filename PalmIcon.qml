import QtQuick
import qs.Commons

Item {
  id: root

  implicitWidth: Style.font.display
  implicitHeight: Style.font.display

  Image {
    anchors.fill: parent
    source: Qt.resolvedUrl("assets/palm-up-hand.svg")
    sourceSize.width: Math.round(Math.max(width, 1) * 2)
    sourceSize.height: Math.round(Math.max(height, 1) * 2)
    fillMode: Image.PreserveAspectFit
    smooth: true
    asynchronous: true
  }
}
