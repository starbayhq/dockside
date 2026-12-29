import QtQuick
import Quickshell
import Quickshell.Hyprland
import Quickshell.Wayland
import qs.Commons
import ".."
import "../../core/Config.js" as Config
import "../../core/Icons.js" as Icons
import "../../core/OmarchyDock.js" as Omarchy

// The settings, laid out like Hatchway: pages on the left, the chosen one on the
// right. Opened from the dock's right-click menu or `omarchy-shell dockside
// settings`. Every change is saved at once.
PanelWindow {
  id: panel

  required property var dock
  readonly property var config: dock.config
  readonly property bool hasBackground: Config.hasBackground(config)
  function t(key, a1, a2) { return panel.dock.t(key, a1, a2) }
  function close() { panel.dock.settingsOpen = false }

  // Null for a moment while it loads.
  readonly property var omarchy: dock.omarchy || ({ ready: false, busy: true, info: {}, pluginEnabled: null, choice: "" })
  function checkOmarchy() { if (panel.dock.omarchy) panel.dock.omarchy.refresh() }

  readonly property var pages: [
    { name: "appearance", icon: "theme" }, { name: "icons", icon: "image" }, { name: "behavior", icon: "behavior" },
    { name: "workspaces", icon: "workspaces" }, { name: "folders", icon: "reveal" }, { name: "about", icon: "about" }
  ]
  readonly property int pageIndex: Math.max(0, pages.findIndex(function(p) { return p.name === panel.dock.settingsPage }))
  readonly property string page: pages[pageIndex].name
  onPageChanged: { scroller.contentY = 0; card.forceActiveFocus() }
  function step(by) { dock.settingsPage = pages[(pageIndex + by + pages.length) % pages.length].name }

  // On the display in front as it opens.
  property var openedOn: null
  screen: openedOn
  visible: !!openedOn
  Component.onCompleted: {
    var name = Hyprland.focusedMonitor ? Hyprland.focusedMonitor.name : "", list = Quickshell.screens
    openedOn = list.find(function(s) { return s.name === name }) || list[0] || null
    checkOmarchy()
  }

  color: "transparent"
  WlrLayershell.namespace: "dockside-settings"
  WlrLayershell.layer: WlrLayer.Overlay
  WlrLayershell.keyboardFocus: WlrKeyboardFocus.OnDemand
  exclusionMode: ExclusionMode.Ignore
  implicitWidth: card.width
  implicitHeight: card.height
  HyprlandFocusGrab { active: panel.visible; windows: [panel]; onCleared: panel.close() }

  Card {
    id: card
    // As large as the launcher, where the display has room for it.
    width: Math.min(Look.px(750), (panel.screen ? panel.screen.width : 1920) - Style.gapsOut * 2)
    height: Math.min(Look.px(520), (panel.screen ? panel.screen.height : 1080) - Style.gapsOut * 2)
    color: Look.opaque
    focus: true
    Accessible.role: Accessible.Dialog
    Accessible.name: panel.t("settings.title") + " — " + panel.t("settings.page." + panel.page)
    Accessible.focusable: true
    Accessible.focused: activeFocus
    Keys.onEscapePressed: panel.close()
    Keys.onUpPressed: panel.step(-1)
    Keys.onDownPressed: panel.step(1)
    Keys.onPressed: function(event) {
      if (event.key !== Qt.Key_PageUp && event.key !== Qt.Key_PageDown) return
      event.accepted = true
      const before = scroller.contentY
      const step = Math.max(1, scroller.height - Look.px(32))
      scroller.cancelFlick()
      Util.clampContentY(scroller, before + (event.key === Qt.Key_PageUp ? -step : step))
      // An off-screen control mustn't keep reacting to the keyboard.
      if (before !== scroller.contentY) card.forceActiveFocus()
    }
    // Tab goes through the page, which follows. When what had the keyboard is
    // gone or hidden, such as a folder's button, it comes back here.
    readonly property Item focused: Window.activeFocusItem
    readonly property bool lost: !focused || focused === Window.contentItem || !focused.visible || !focused.enabled
    onFocusedChanged: Qt.callLater(card.follow)
    onLostChanged: Qt.callLater(card.follow)
    function follow() {
      if (!panel.visible) return
      if (lost) forceActiveFocus()
      else scroller.reveal(focused)
    }

    Item {
      id: header
      x: card.borderLeft
      y: card.borderTop
      width: card.width - card.borderLeft - card.borderRight
      height: Look.px(56)
      Logo { id: mark; x: Look.px(18); anchors.verticalCenter: parent.verticalCenter; size: Look.px(24) }
      Label {
        x: mark.x + mark.width + Look.px(12)
        anchors.verticalCenter: parent.verticalCenter
        size: Style.font.heading
        text: panel.t("settings.title")
      }
      Rectangle { anchors.bottom: parent.bottom; width: parent.width; height: Style.spacing.hairline; color: Look.line }
    }

    ListView {
      id: sidebar
      x: card.borderLeft + Look.px(8)
      y: header.y + header.height + Look.px(8)
      width: Look.px(180)
      height: Math.max(0, footer.y - y - Look.px(8))
      clip: true
      boundsBehavior: Flickable.StopAtBounds
      keyNavigationEnabled: false
      currentIndex: panel.pageIndex
      highlightMoveDuration: 0
      Accessible.role: Accessible.PageTabList
      model: panel.pages
      delegate: Rectangle {
        id: entry
        required property var modelData
        required property int index
        readonly property bool selected: index === panel.pageIndex
        width: sidebar.width
        height: Math.max(Look.px(28), Math.min(Look.px(38), Math.floor(sidebar.height / panel.pages.length)))
        Accessible.role: Accessible.PageTab
        Accessible.name: panel.t("settings.page." + modelData.name)
        Accessible.selectable: true
        Accessible.selected: selected
        Accessible.onPressAction: panel.dock.settingsPage = modelData.name
        radius: Style.cornerRadius
        color: selected ? Look.selectedBackground : entryMouse.containsMouse ? Util.alpha(Look.foreground, 0.04) : "transparent"
        Label {
          x: Look.px(12)
          width: Look.px(18)
          anchors.verticalCenter: parent.verticalCenter
          horizontalAlignment: Text.AlignHCenter
          text: Icons.glyph(entry.modelData.icon)
          color: entry.selected ? Look.selectedAccent : Look.foreground
          opacity: entry.selected ? 1 : 0.75
          size: Look.px(14)
        }
        Label {
          x: Look.px(40)
          width: parent.width - x - Look.px(8)
          anchors.verticalCenter: parent.verticalCenter
          elide: Text.ElideRight
          text: panel.t("settings.page." + entry.modelData.name)
          color: entry.selected ? Look.selectedForeground : Look.foreground
        }
        MouseArea {
          id: entryMouse
          anchors.fill: parent
          hoverEnabled: true
          cursorShape: Qt.PointingHandCursor
          onClicked: panel.dock.settingsPage = entry.modelData.name
        }
      }
    }
    Rectangle {
      id: split
      x: sidebar.x + sidebar.width + Look.px(8)
      y: header.y + header.height
      width: Style.spacing.hairline
      height: footer.y - y
      color: Look.line
    }

    Flickable {
      id: scroller
      x: split.x + Look.px(20)
      y: split.y
      width: card.width - card.borderRight - x - Look.px(20)
      height: footer.y - y
      contentHeight: column.implicitHeight + Look.px(40)
      clip: true
      boundsBehavior: Flickable.StopAtBounds
      function reveal(item) {
        for (var p = item; p !== column; p = p.parent) if (!p) return
        var room = Look.px(40), at = item.mapToItem(contentItem, 0, 0).y
        contentY = Math.max(0, Math.min(at - room, Math.max(contentY, at + item.height + room - height)))
        followedTo = contentY
      }
      // Something above can push it away, unless the user has scrolled since.
      property real followedTo: -1
      onContentHeightChanged: if (contentY === followedTo) Qt.callLater(card.follow)

      Item {
        id: column
        y: Look.px(20)
        width: scroller.width
        implicitHeight: children.reduce(function(most, item) { return Math.max(most, item.visible ? item.height : 0) }, 0)

        Page {
          name: "appearance"
          Choice {
            option: "background"
            label: panel.t("settings.background")
            hint: panel.hasBackground ? panel.t("settings.backgroundHint") : panel.t("settings.noBackgroundHint")
            options: ["theme", "bar", "black", "accent", "none"]
          }
          Slider {
            option: "opacity"
            visible: panel.config.background !== "none"
            label: panel.t("settings.opacity")
            to: 100
            unit: "%"
          }
          Switch { option: "blur"; visible: panel.hasBackground; label: panel.t("settings.blur"); hint: panel.t("settings.blurHint") }
          Switch { option: "shadow"; visible: panel.hasBackground; label: panel.t("settings.shadow") }
          Switch { option: "border"; visible: panel.config.background !== "none"; label: panel.t("settings.border") }
          Choice {
            option: "corners"
            label: !panel.hasBackground && !panel.config.border ? panel.t("settings.workspaceCorners") : panel.t("settings.corners")
            hint: panel.hasBackground ? panel.t("settings.cornersHint")
              : panel.config.border ? panel.t("settings.borderCornersHint") : panel.t("settings.workspaceCornersHint")
            options: ["theme", "rounded", "square"]
          }
          Slider {
            option: "radius"
            visible: panel.config.corners === "rounded"
            label: panel.t("settings.radius")
            to: 32
            unit: " px"
          }
          Choice { option: "density"; label: panel.t("settings.density"); options: Config.DENSITIES }
        }

        Page {
          name: "icons"
          Slider { option: "iconSize"; label: panel.t("settings.iconSize"); from: 24; to: 64; unit: " px" }
          Choice {
            option: "iconSet"
            label: panel.t("settings.iconSet")
            hint: panel.t("settings.iconSetHint")
            options: [""].concat(panel.dock.icons.sets)
            nameOf: function(v) {
              if (v === "") return panel.t("settings.iconSet.omarchy")
              var key = "settings.iconSet." + v, name = panel.t(key)
              return name !== key ? name : v.charAt(0).toUpperCase() + v.slice(1)
            }
          }
          Choice { option: "hover"; label: panel.t("settings.hover"); options: ["scale", "lift", "glow", "none"] }
          Choice {
            option: "attention"
            label: panel.t("settings.attention")
            hint: panel.t("settings.attentionHint")
            options: ["bounce", "pulse", "off"]
          }
          Switch { option: "agentStatus"; label: panel.t("settings.agentStatus"); hint: panel.t("settings.agentStatusHint") }
          Switch { option: "agentIcons"; label: panel.t("settings.agentIcons"); hint: panel.t("settings.agentIconsHint") }
        }

        Page {
          name: "behavior"
          Choice {
            option: "position"
            label: panel.t("settings.position")
            hint: panel.dock.barEdge ? panel.t("settings.positionHint") : ""
            options: panel.dock.positions
            value: panel.dock.position
          }
          Choice {
            option: "autohide"
            label: panel.t("settings.autohide")
            hint: panel.t("settings.autohideHint")
            options: ["off", "smart", "always"]
          }
          Choice {
            option: "menuButton"
            label: panel.t("settings.menuButton")
            hint: panel.t("settings.menuButtonHint")
            options: ["grid", "menu", "hidden"]
          }
          Choice {
            option: "motion"
            label: panel.t("settings.motion")
            hint: panel.t("settings.motionHint")
            options: ["theme", "reduced", "off"]
          }
          Choice {
            readonly property var info: panel.omarchy.info
            visible: panel.omarchy.ready && !!info.known
            enabled: !panel.omarchy.busy && panel.omarchy.pluginEnabled !== null
            opacity: enabled ? 1 : 0.55
            label: panel.t("settings.omarchyDock")
            hint: info.needsRestart ? panel.t("settings.dockUnavailable")
              : info.needsVisibility ? panel.t("settings.minimizeUnavailable")
              : panel.t("settings.omarchyDockHint." + (panel.omarchy.choice || "off"))
            options: panel.omarchy.pluginEnabled !== null ? Omarchy.CHOICES : ["off", "on"]
            value: panel.omarchy.choice
            nameOf: function(v) { return panel.t("settings.omarchyDock." + v) }
            onPicked: function(v) { panel.dock.omarchy.setMode(v) }
          }
          HintButton {
            visible: panel.omarchy.ready && !panel.omarchy.busy && !!panel.omarchy.info.needsVisibility
            outlined: true
            title: panel.t("settings.enableMinimize")
            onClicked: panel.dock.omarchy.setMode("minimize")
          }
          HintButton {
            visible: panel.omarchy.ready && !panel.omarchy.busy
              && (!panel.omarchy.info.known || panel.omarchy.pluginEnabled === null || panel.omarchy.info.needsRestart)
            outlined: true
            title: panel.t("settings.retryDock")
            onClicked: panel.checkOmarchy()
          }
          Setting {
            label: panel.t("settings.launcherShortcuts")
            hint: panel.t("settings.launcherShortcutsHint")
            HintButton {
              objectName: "copyLauncherShortcuts"
              outlined: true
              title: panel.t(copied.running ? "settings.shortcutsCopied" : "settings.copyShortcuts")
              onClicked: {
                Quickshell.clipboardText = 'o.rebind("SUPER + ALT + SPACE", "Dockside apps", hl.dsp.global("dockside:apps"))'
                copied.restart()
              }
              Timer { id: copied; interval: 2200 }
            }
          }
        }

        Page {
          name: "workspaces"
          Switch { option: "defaultSpaces"; label: panel.t("settings.defaultSpaces"); hint: panel.t("settings.defaultSpacesHint") }
          Switch { option: "collapse"; label: panel.t("settings.collapse"); hint: panel.t("settings.collapseHint") }
          Switch { option: "collapseSingle"; label: panel.t("settings.collapseSingle"); hint: panel.t("settings.collapseSingleHint") }
          Switch { option: "previews"; label: panel.t("settings.previews"); hint: panel.t("settings.previewsHint") }
          Switch { option: "minimizedPreviews"; label: panel.t("settings.minimizedPreviews"); hint: panel.t("settings.minimizedPreviewsHint") }
          Switch { option: "layoutIcons"; label: panel.t("settings.layoutIcons"); hint: panel.t("settings.layoutIconsHint") }
        }

        Page {
          name: "folders"
          Hint { text: panel.t("settings.folderDropHint") }
          Column {
            width: parent.width
            Repeater {
              model: panel.config.folders
              delegate: Item {
                id: folder
                required property var modelData
                required property int index
                width: column.width
                height: Look.px(42)
                Image {
                  id: picture
                  anchors.verticalCenter: parent.verticalCenter
                  width: Look.px(22)
                  height: width
                  sourceSize: Qt.size(width * 2, height * 2)
                  source: panel.dock.files ? panel.dock.files.folderIcon(folder.modelData.icon) : ""
                }
                Label {
                  id: folderName
                  x: Look.px(32)
                  anchors.verticalCenter: parent.verticalCenter
                  width: Math.min(implicitWidth, Look.px(180))
                  elide: Text.ElideRight
                  text: folder.modelData.name
                }
                Label {
                  anchors.left: folderName.right
                  anchors.leftMargin: Look.px(8)
                  anchors.right: remove.left
                  anchors.rightMargin: Look.px(8)
                  anchors.baseline: folderName.baseline
                  elide: Text.ElideMiddle
                  size: Style.font.bodySmall
                  opacity: 0.55
                  text: folder.modelData.path
                }
                HintButton {
                  id: remove
                  anchors.right: parent.right
                  anchors.verticalCenter: parent.verticalCenter
                  outlined: true
                  title: panel.t("settings.remove")
                  Accessible.name: title + " " + folder.modelData.name
                  Accessible.description: folder.modelData.path
                  onClicked: panel.dock.editFolder(folder.index, null)
                }
              }
            }
          }
          Row {
            spacing: Look.px(8)
            Rectangle {
              id: field
              width: column.width - add.width - parent.spacing
              height: add.height
              radius: Style.cornerRadius
              color: Util.alpha(Look.foreground, 0.06)
              border.width: 1
              border.color: input.activeFocus ? Look.accent : Util.alpha(Look.foreground, 0.15)
              function submit() { if (panel.dock.addFolder(input.text.trim())) input.text = "" }
              TextInput {
                id: input
                anchors.fill: parent
                anchors.leftMargin: Look.px(10)
                anchors.rightMargin: Look.px(10)
                verticalAlignment: TextInput.AlignVCenter
                clip: true
                activeFocusOnTab: true
                Accessible.role: Accessible.EditableText
                Accessible.name: panel.t("settings.page.folders")
                Accessible.description: panel.t("settings.folderPath")
                color: Look.foreground
                selectionColor: Util.alpha(Look.foreground, 0.2)
                selectedTextColor: color
                font.family: Look.fontFamily
                font.pixelSize: Style.font.body
                onAccepted: field.submit()
                Keys.onEscapePressed: panel.close()
                Label { anchors.verticalCenter: parent.verticalCenter; visible: !input.text; opacity: 0.45; text: panel.t("settings.folderPath") }
              }
            }
            HintButton { id: add; outlined: true; title: panel.t("settings.folderAdd"); onClicked: field.submit() }
          }
        }

        Page {
          name: "about"
          Row {
            spacing: Look.px(12)
            Logo { id: aboutLogo; size: Look.px(40) }
            Column {
              anchors.verticalCenter: aboutLogo.verticalCenter
              spacing: Look.px(2)
              Label { size: Style.font.heading; text: "Dockside for Deck" }
              Label { size: Style.font.bodySmall; opacity: 0.55; visible: panel.dock.version !== ""; text: panel.t("settings.version", panel.dock.version) }
            }
          }
          Hint { text: panel.t("settings.aboutText") }
          Hint { text: panel.t("settings.license") }
        }
      }
    }
    Fade { view: scroller; over: card.color }

    Footer {
      id: footer
      x: card.borderLeft
      y: card.height - card.borderBottom - height
      width: header.width
      logo: true
      title: panel.t("settings.page." + panel.page)
      HintButton { title: panel.t("settings.close"); key: "Esc"; onClicked: panel.close() }
    }
  }

  // ---- building blocks ----------------------------------------------------------------

  component Page: Column {
    property string name
    visible: panel.page === name
    width: column.width
    spacing: Look.px(22)
  }

  component Hint: Label {
    width: column.width
    visible: text !== ""
    wrapMode: Text.WordWrap
    size: Style.font.bodySmall
    opacity: 0.6
    lineHeight: 1.2
  }

  // A name, a line of help and what changes it.
  component Setting: Column {
    id: setting
    property string label
    property string hint
    default property alias control: control.data
    width: column.width
    spacing: Look.px(4)
    Label { text: setting.label }
    Hint { text: setting.hint }
    Item { id: control; width: parent.width; height: childrenRect.height + Look.px(4) }
  }

  component Choice: Setting {
    id: choice
    // A key of the settings file, or none with a `value` and `picked` of its own.
    property string option: ""
    property var value: option ? panel.config[option] : undefined
    property var options: []
    property var nameOf: function(v) { return panel.t("settings.option." + v) }
    signal picked(var value)
    Flow {
      y: Look.px(4)
      width: parent.width
      spacing: Look.px(6)
      Repeater {
        model: choice.options
        delegate: HintButton {
          required property var modelData
          outlined: true
          chosen: choice.value === modelData
          title: choice.nameOf(modelData)
          Accessible.role: Accessible.RadioButton
          Accessible.description: choice.label
          Accessible.checkable: true
          onClicked: if (choice.option) panel.dock.setOption(choice.option, modelData); else choice.picked(modelData)
        }
      }
    }
  }

  // Saved once it is let go.
  component Slider: Column {
    id: slider
    required property string option
    property string label
    property real from: 0
    property real to: 100
    property string unit: ""
    readonly property real value: panel.config[option]
    property real live: value
    onValueChanged: if (!drag.pressed) live = value
    readonly property real part: (live - from) / (to - from)
    width: column.width
    spacing: Look.px(4)
    activeFocusOnTab: true
    function step(by) {
      if (!visible || !enabled) return
      live = Math.max(from, Math.min(to, Math.round(live) + by))
      if (live !== value) panel.dock.setOption(option, live)
    }
    Keys.onLeftPressed: step(-1)
    Keys.onRightPressed: step(1)
    Keys.onPressed: function(event) {
      if (event.key === Qt.Key_Home) step(from - to)
      else if (event.key === Qt.Key_End) step(to - from)
      else return
      event.accepted = true
    }
    Accessible.role: Accessible.Slider
    Accessible.name: label + " " + Math.round(live) + unit
    Accessible.onDecreaseAction: step(-1)
    Accessible.onIncreaseAction: step(1)
    Item {
      width: parent.width
      height: name.implicitHeight
      Label { id: name; text: slider.label }
      Label { anchors.right: parent.right; opacity: 0.6; text: Math.round(slider.live) + slider.unit }
    }
    Item {
      width: parent.width
      height: Look.px(20)
      Rectangle {
        anchors.verticalCenter: parent.verticalCenter
        width: parent.width
        height: Look.px(4)
        radius: Math.min(Style.cornerRadius, height / 2)
        color: Util.alpha(Look.foreground, 0.12)
        Rectangle { width: knob.x + knob.width / 2; height: parent.height; radius: parent.radius; color: Look.accent }
      }
      Rectangle {
        id: knob
        x: (parent.width - width) * slider.part
        anchors.verticalCenter: parent.verticalCenter
        width: Look.px(14)
        height: width
        radius: Math.min(Style.cornerRadius, width / 2)
        color: Look.accent
        border.width: 2
        border.color: Look.opaque
        FocusRing { shown: slider.activeFocus }
      }
      MouseArea {
        id: drag
        anchors.fill: parent
        cursorShape: Qt.PointingHandCursor
        function follow(event) {
          var at = (event.x - knob.width / 2) / (width - knob.width)
          slider.live = Math.round(slider.from + Math.max(0, Math.min(1, at)) * (slider.to - slider.from))
        }
        onPressed: function(event) { follow(event) }
        onPositionChanged: function(event) { if (pressed) follow(event) }
        onReleased: if (slider.live !== slider.value) panel.dock.setOption(slider.option, slider.live)
        onCanceled: slider.live = slider.value
      }
    }
  }

  component Switch: Item {
    id: toggle
    required property string option
    property string label
    property string hint
    readonly property bool on: panel.config[option] === true
    function flip() { if (visible && enabled) panel.dock.setOption(option, !on) }
    activeFocusOnTab: true
    Keys.onPressed: function(event) {
      if ([Qt.Key_Space, Qt.Key_Return, Qt.Key_Enter].indexOf(event.key) < 0) return
      event.accepted = true
      if (!event.isAutoRepeat) toggle.flip()
    }
    Accessible.role: Accessible.CheckBox
    Accessible.name: label
    Accessible.description: hint
    Accessible.checkable: true
    Accessible.checked: on
    Accessible.onToggleAction: flip()
    Accessible.onPressAction: flip()
    width: column.width
    height: Math.max(track.height, words.height)
    Column {
      id: words
      width: parent.width - track.width - Look.px(20)
      spacing: Look.px(4)
      Label { text: toggle.label }
      Hint { width: parent.width; text: toggle.hint }
    }
    Rectangle {
      id: track
      anchors.right: parent.right
      anchors.verticalCenter: parent.verticalCenter
      width: Look.px(32)
      height: Look.px(18)
      radius: Math.min(Style.cornerRadius, height / 2)
      color: toggle.on ? Look.accent : Util.alpha(Look.foreground, 0.12)
      Behavior on color { ColorAnimation { duration: panel.dock.duration(150) } }
      Rectangle {
        x: toggle.on ? parent.width - width - 2 : 2
        y: 2
        width: parent.height - 4
        height: width
        radius: Math.min(Style.cornerRadius, height / 2)
        color: toggle.on ? Look.opaque : Util.alpha(Look.foreground, 0.6)
        Behavior on x { NumberAnimation { duration: panel.dock.duration(150); easing.type: Easing.OutCubic } }
      }
      FocusRing { shown: toggle.activeFocus }
    }
    MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: toggle.flip() }
  }
}
