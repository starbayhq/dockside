import QtQuick
import qs.Commons

// The welcome card, shown once: a speech bubble next to the apps button, or at
// the dock's start without one. It offers to hide Omarchy's own dock and says
// where the settings are. Closing it changes nothing.
Item {
  id: card
  objectName: "docksideWelcome"

  required property var dockWindow
  property real maxWidth: 360
  property real maxHeight: 360
  // Where the beak points, along the dock from the card's own start.
  property real anchorOffset: -1

  readonly property var dock: dockWindow.dock
  readonly property var omarchy: dock.omarchy
  // Omarchy's dock is hidden already, or on screen next to this one.
  readonly property bool hidden: omarchy.hidden
  readonly property bool active: omarchy.active
  readonly property bool offers: hidden || active
  property bool expanded: false

  readonly property string pos: dockWindow.position
  readonly property bool vertical: dockWindow.vertical
  readonly property int pad: Math.min(Look.px(18), Math.max(Look.px(8), Math.floor(maxHeight / 16)))
  readonly property int edge: Look.borderSpec.widths && Look.borderSpec.widths.top > 0 ? Look.borderSpec.widths.top : 1
  readonly property int beakSide: 2 * Look.px(6)
  readonly property int beakHalf: Math.ceil(beakSide * Math.SQRT1_2)
  readonly property int beakDepth: Math.max(0, beakHalf - edge)

  // Animate once. Re-reading settings while the card is open must
  // never put an already finished entrance back at zero opacity.
  property real reveal: 0
  Component.onCompleted: if (dock.duration(200) > 0) appear.start(); else reveal = 1
  NumberAnimation { id: appear; target: card; property: "reveal"; to: 1; duration: card.dock.duration(200); easing.type: Easing.OutCubic }
  opacity: reveal
  transform: Translate {
    x: -card.dockWindow.inwardX * (1 - card.reveal) * Look.px(8)
    y: -card.dockWindow.inwardY * (1 - card.reveal) * Look.px(8)
  }

  readonly property int bubbleWidth: Math.max(0, Math.min(maxWidth - (vertical ? beakDepth : 0), Look.px(440)))
  // Keep the actions in reach. If stacking them would squeeze out the
  // explanation, let them scroll together with it below the title.
  readonly property int topSpace: pad * 2 + header.height + Look.px(10)
  readonly property int controls: details.height + Look.px(14) + actions.height
  readonly property int bubbleHeight: Math.max(0, Math.min(maxHeight - (vertical ? 0 : beakDepth),
    topSpace + Math.ceil(body.implicitHeight) + controls))
  readonly property bool scrollActions: bubbleHeight - topSpace - controls < Math.min(Look.px(54), body.implicitHeight)
  width: bubbleWidth + (vertical ? beakDepth : 0)
  height: bubbleHeight + (vertical ? 0 : beakDepth)

  Card {
    id: bubble
    x: card.pos === "left" ? card.beakDepth : 0
    y: card.pos === "top" ? card.beakDepth : 0
    width: card.bubbleWidth
    height: card.bubbleHeight
    color: Look.opaque

    Item {
      id: header
      x: card.pad
      y: card.pad
      width: parent.width - card.pad * 2
      height: Look.px(26)
      Logo { id: logo; objectName: "welcomeLogo"; anchors.verticalCenter: parent.verticalCenter; size: Look.px(24) }
      Label {
        objectName: "welcomeTitle"
        x: logo.width + Look.px(10)
        anchors.verticalCenter: parent.verticalCenter
        width: parent.width - x
        elide: Text.ElideRight
        size: Style.font.title
        font.weight: Font.DemiBold
        text: card.dock.t(card.offers ? "onboarding.welcomeTitle" : "onboarding.settingsTitle")
      }
    }

    Flickable {
      id: scroll
      objectName: "welcomeScroll"
      x: card.pad
      y: header.y + header.height + Look.px(10)
      width: header.width
      height: Math.max(0, card.bubbleHeight - card.topSpace - (card.scrollActions ? 0 : card.controls))
      contentHeight: Math.ceil(body.implicitHeight) + (card.scrollActions ? card.controls : 0)
      clip: true
      interactive: contentHeight > height
      boundsBehavior: Flickable.StopAtBounds
      Label {
        id: body
        objectName: "welcomeBody"
        width: scroll.width
        wrapMode: Text.Wrap
        lineHeight: 1.25
        opacity: 0.75
        text: {
          var d = card.dock
          var tip = d.t(d.config.menuButton !== "hidden" ? "onboarding.settingsBody" : "onboarding.settingsBodyNoButton")
          if (!card.offers) return tip + "\n" + d.t("onboarding.terminal")
          var out = [d.t(card.active ? "onboarding.turnOffBody" : "onboarding.hiddenBody"), d.t("onboarding.later") + " " + tip]
          if (card.expanded) out.push(d.t("onboarding.moreInfo"), d.t("onboarding.privacy"))
          return out.join("\n\n")
        }
      }
    }
    Rectangle {
      visible: scroll.interactive
      x: scroll.x + scroll.width + Look.px(6)
      y: scroll.y + scroll.height * scroll.visibleArea.yPosition
      width: 3
      height: scroll.height * scroll.visibleArea.heightRatio
      radius: Math.min(Style.cornerRadius, 1.5)
      color: Util.alpha(Look.foreground, 0.3)
    }

    Item {
      id: details
      objectName: "welcomeDetails"
      parent: card.scrollActions ? scroll.contentItem : bubble
      x: card.scrollActions ? 0 : card.pad
      y: card.scrollActions ? Math.ceil(body.implicitHeight) : scroll.y + scroll.height
      visible: card.offers
      width: more.implicitWidth
      height: visible ? Look.px(30) : 0
      Label {
        id: more
        anchors.bottom: parent.bottom
        text: card.dock.t(card.expanded ? "onboarding.less" : "onboarding.details")
        color: Look.accent
        font.underline: moreMouse.containsMouse
      }
      MouseArea {
        id: moreMouse
        anchors.fill: parent
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        onClicked: { card.expanded = !card.expanded; scroll.contentY = 0 }
      }
    }

    // Side by side when they fit, or else one above the other.
    Grid {
      id: actions
      parent: details.parent
      x: details.x
      y: details.y + details.height + Look.px(14)
      width: header.width
      spacing: Look.px(8)
      readonly property var all: card.offers ? [primary, second, keep] : [primary, second]
      readonly property real widest: Math.max.apply(null, all.map(function(b) { return b.implicitWidth }))
      columns: widest * all.length + spacing * (all.length - 1) <= width ? all.length : 1
      readonly property real cell: (width - spacing * (columns - 1)) / columns
      HintButton {
        id: primary
        objectName: "welcomePrimary"
        width: actions.cell
        height: Look.px(34)
        outlined: true
        primary: true
        title: card.dock.t(card.offers ? "onboarding.disable" : "onboarding.openSettings")
        onClicked: {
          if (card.offers) { card.omarchy.setMode("minimize", true); return }
          card.omarchy.dismiss()
          card.dock.settingsPage = "behavior"
          card.dock.settingsOpen = true
        }
      }
      HintButton {
        id: second
        objectName: "welcomeSecondary"
        width: actions.cell
        height: Look.px(34)
        outlined: true
        title: card.dock.t(card.hidden ? "onboarding.restoreDock" : card.active ? "onboarding.turnOff" : "onboarding.gotIt")
        onClicked: if (card.offers) card.omarchy.setMode(card.hidden ? "on" : "off", true); else card.omarchy.dismiss()
      }
      HintButton {
        id: keep
        objectName: "welcomeKeep"
        visible: card.offers
        width: actions.cell
        height: Look.px(34)
        outlined: true
        title: card.dock.t(card.hidden ? "onboarding.keepHidden" : "onboarding.keepBoth")
        onClicked: card.omarchy.dismiss()
      }
    }
  }

  // The beak: a turned square, cut off where it meets the card so that the two
  // borders join without a seam.
  Item {
    objectName: "welcomeBeak"
    readonly property real margin: bubble.radius + card.beakHalf
    readonly property real span: card.vertical ? bubble.height : bubble.width
    readonly property real at: Math.round(Math.max(margin, Math.min(span - margin, card.anchorOffset >= 0 ? card.anchorOffset : margin)) - card.beakHalf)
    visible: span >= margin * 2
    clip: true
    width: card.vertical ? card.beakHalf : card.beakHalf * 2
    height: card.vertical ? card.beakHalf * 2 : card.beakHalf
    x: card.pos === "left" ? 0 : card.pos === "right" ? bubble.width - card.edge : at
    y: card.pos === "top" ? 0 : card.pos === "bottom" ? bubble.height - card.edge : at
    Rectangle {
      width: card.beakSide
      height: width
      rotation: 45
      antialiasing: true
      color: Look.opaque
      border.width: card.edge
      border.color: Look.borderSpec.color
      x: card.pos === "left" ? parent.width - width / 2 : card.pos === "right" ? -width / 2 : (parent.width - width) / 2
      y: card.pos === "top" ? parent.height - height / 2 : card.pos === "bottom" ? -height / 2 : (parent.height - height) / 2
    }
  }
}
