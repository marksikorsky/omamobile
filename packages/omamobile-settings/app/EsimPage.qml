// SPDX-License-Identifier: MIT
// eSIM: the profiles on the phone's eSIM chip, which one the phone uses, and
// adding or deleting one. Every action runs backends/esim.sh, which starts
// omamobile-esim@ACTION.service as root; the mobile network restarts while
// a switch or a delete runs. A delete is asked twice: a deleted profile
// can't be downloaded again with the same activation code.
import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import "."
ColumnLayout {
    id: page
    spacing: 14
    property var profiles: []
    property bool busy: true
    property string busyText: qsTr("Reading the eSIM...")
    property string status: ""
    property bool failed: false
    property string selected: ""
    property string deleting: ""
    property bool adding: false
    property bool modemOff: false
    property string addError: ""
    property int reqId: -1
    // SGP.22's activation code, as the root helper checks it again
    readonly property var activationRe: /^LPA:1\$[A-Za-z0-9.-]{1,253}(:[0-9]{1,5})?\$[A-Za-z0-9._~+\/=:-]{0,128}(\$[A-Za-z0-9.]{0,64}){0,2}$/
    function title(p) { return p.nickname || p.provider || p.name || qsTr("eSIM profile") }
    function subtitle(p) {
        const parts = []
        if (p.name && p.name !== title(p)) parts.push(p.name)
        parts.push(p.enabled ? qsTr("In use") : qsTr("Off"))
        return parts.join(" · ")
    }
    function initial(p) { return (title(p).match(/[A-Za-z0-9]/) || ["?"])[0].toUpperCase() }
    function run(args, text) {
        busy = true; busyText = text; status = ""; failed = false
        selected = ""; deleting = ""
        reqId = actions.run("esim", args)
    }
    function token(code, confirm) {
        return Qt.btoa(code + "\n" + confirm).replace(/\+/g, "-").replace(/\//g, "_").replace(/=+$/, "")
    }
    function download() {
        const code = codeField.text.trim().replace(/\s+/g, "")
        const confirm = confirmField.text.trim()
        if (!activationRe.test(code)) { addError = qsTr("That doesn't look like an activation code. It starts with LPA:1$ and has two $ signs."); return }
        if (!/^[A-Za-z0-9]{0,32}$/.test(confirm)) { addError = qsTr("The confirmation code has only letters and digits."); return }
        const t = token(code, confirm)
        if (t.length > 224) { addError = qsTr("That activation code is too long."); return }
        addError = ""; adding = false
        codeField.text = ""; confirmField.text = ""
        run(["download", t], qsTr("Downloading the eSIM... this can take a minute. Keep Wi-Fi on."))
    }
    function apply(r, first) {
        modemOff = r.error === "modem-off"
        if (modemOff) { busy = false; status = qsTr("The modem is off. Turn on the mobile network to manage the eSIM."); return }
        if (r.profiles === null || r.profiles === undefined) {
            if (first) { run(["list"], qsTr("Reading the eSIM...")); return }
            busy = false; failed = true; status = r.error ? r.error : qsTr("The eSIM did not answer."); return
        }
        busy = false
        const before = profiles.map(p => p.iccid)
        profiles = r.profiles
        if (r.error) { failed = true; status = qsTr("That did not work: %1").arg(r.error); return }
        const added = profiles.filter(p => before.length && before.indexOf(p.iccid) < 0)
        if (added.length) status = qsTr("%1 is on the phone. Choose it to use it.").arg(title(added[0]))
        else if (!profiles.length) status = qsTr("There are no profiles on this eSIM.")
        else {
            const on = profiles.filter(p => p.enabled)
            status = on.length ? qsTr("The phone uses %1. Choose another profile to switch.").arg(title(on[0]))
                               : qsTr("No profile is on. Choose one to use it.")
        }
    }
    Connections {
        target: actions
        function onFinished(tool, r, id) { if (tool === "esim" && id === page.reqId) page.apply(r, page.firstRead) }
    }
    property bool firstRead: true
    Component.onCompleted: reqId = actions.run("esim", ["get"])
    onProfilesChanged: firstRead = false

    RowLayout {
        Layout.fillWidth: true
        spacing: 10
        BusyIndicator { visible: page.busy; running: page.busy; Layout.preferredWidth: 28; Layout.preferredHeight: 28 }
        SettingsLabel {
            text: page.busy ? page.busyText : page.status
            color: page.busy ? backend.foreground : page.failed ? SettingsStyle.error : backend.muted
            font.pixelSize: SettingsStyle.fontPx(13); wrapMode: Text.Wrap; Layout.fillWidth: true
        }
    }

    // Adding: the activation code under the carrier's QR code
    ColumnLayout {
        visible: page.adding
        Layout.fillWidth: true
        spacing: 10
        SettingsLabel {
            text: qsTr("Add eSIM")
            color: backend.foreground; font.pixelSize: SettingsStyle.fontPx(17); Layout.fillWidth: true
        }
        SettingsLabel {
            text: qsTr("Enter the activation code your carrier gave you. It is printed under the QR code and starts with LPA:1$. The phone needs Wi-Fi to download it.")
            color: backend.muted; font.pixelSize: SettingsStyle.fontPx(13); wrapMode: Text.Wrap; Layout.fillWidth: true
        }
        SettingsTextField {
            id: codeField
            Layout.fillWidth: true
            placeholderText: qsTr("Activation code (LPA:1$...)")
            inputMethodHints: Qt.ImhNoAutoUppercase | Qt.ImhNoPredictiveText | Qt.ImhPreferLatin
            onTextEdited: page.addError = ""
            onAccepted: confirmField.forceActiveFocus()
        }
        SettingsTextField {
            id: confirmField
            Layout.fillWidth: true
            placeholderText: qsTr("Confirmation code, if your carrier gave one")
            inputMethodHints: Qt.ImhNoAutoUppercase | Qt.ImhNoPredictiveText | Qt.ImhPreferLatin
            onTextEdited: page.addError = ""
            onAccepted: page.download()
        }
        SettingsLabel {
            visible: page.addError !== ""
            text: page.addError
            color: SettingsStyle.error; font.pixelSize: SettingsStyle.fontPx(13); wrapMode: Text.Wrap; Layout.fillWidth: true
        }
        RowLayout {
            spacing: 8
            SettingsButton {
                text: qsTr("Download")
                highlighted: true
                enabled: !page.busy && codeField.text.trim() !== ""
                Layout.fillWidth: true
                onClicked: page.download()
            }
            SettingsButton { text: qsTr("Cancel"); flat: true; onClicked: { page.adding = false; page.addError = "" } }
        }
    }

    ListView {
        id: list
        visible: !page.adding
        Layout.fillWidth: true; Layout.fillHeight: true
        clip: true; spacing: 10
        model: page.profiles
        ScrollBar.vertical: SettingsScrollBar {}
        delegate: SettingsItemDelegate {
            id: row
            required property var modelData
            readonly property bool open: page.selected === modelData.iccid
            readonly property bool confirming: page.deleting === modelData.iccid
            width: list.width
            enabled: !page.busy
            highlighted: modelData.enabled
            implicitHeight: body.implicitHeight + 28
            onClicked: { page.deleting = ""; page.selected = open ? "" : modelData.iccid }
            contentItem: ColumnLayout {
                id: body
                spacing: 12
                RowLayout {
                    spacing: 14
                    Rectangle {
                        Layout.preferredWidth: 40; Layout.preferredHeight: 40
                        radius: SettingsStyle.radius(40, 40)
                        color: row.modelData.enabled ? SettingsStyle.accent : SettingsStyle.fill("selected")
                        SettingsLabel {
                            anchors.centerIn: parent; text: page.initial(row.modelData)
                            font.pixelSize: SettingsStyle.fontPx(18); font.weight: Font.DemiBold
                            color: row.modelData.enabled ? SettingsStyle.background : backend.foreground
                        }
                    }
                    ColumnLayout {
                        Layout.fillWidth: true; spacing: 4
                        SettingsLabel { text: page.title(row.modelData); color: backend.foreground; font.pixelSize: SettingsStyle.fontPx(17); wrapMode: Text.Wrap; Layout.fillWidth: true }
                        SettingsLabel { text: page.subtitle(row.modelData); color: row.modelData.enabled ? SettingsStyle.accent : backend.muted; font.pixelSize: SettingsStyle.fontPx(13); wrapMode: Text.Wrap; Layout.fillWidth: true }
                    }
                    SettingsLabel { text: row.open ? "⌃" : "›"; color: backend.muted; font.pixelSize: SettingsStyle.fontPx(22); Accessible.ignored: true }
                }
                SettingsLabel {
                    visible: row.open
                    text: row.confirming
                        ? qsTr("Delete %1 for good? Its activation code won't download it again: you would need a new one from the carrier.").arg(page.title(row.modelData))
                        : row.modelData.enabled
                        ? qsTr("Turning it off leaves the phone without mobile service until you choose a profile.")
                        : qsTr("The mobile network restarts for a few seconds while the phone switches.")
                    color: row.confirming ? SettingsStyle.error : backend.muted
                    font.pixelSize: SettingsStyle.fontPx(13); wrapMode: Text.Wrap; Layout.fillWidth: true
                }
                RowLayout {
                    visible: row.open && !row.confirming
                    spacing: 8
                    SettingsButton {
                        text: row.modelData.enabled ? qsTr("Turn off") : qsTr("Use this eSIM")
                        highlighted: !row.modelData.enabled
                        Layout.fillWidth: true
                        onClicked: row.modelData.enabled
                            ? page.run(["disable", row.modelData.iccid], qsTr("Turning off %1...").arg(page.title(row.modelData)))
                            : page.run(["enable", row.modelData.iccid], qsTr("Switching to %1... the mobile network restarts.").arg(page.title(row.modelData)))
                    }
                    SettingsButton {
                        text: qsTr("Delete")
                        flat: true
                        contentItem: SettingsLabel { text: parent.text; color: SettingsStyle.error; horizontalAlignment: Text.AlignHCenter; verticalAlignment: Text.AlignVCenter; font.pixelSize: SettingsStyle.fontPx(15) }
                        onClicked: page.deleting = row.modelData.iccid
                    }
                    SettingsButton { text: qsTr("Cancel"); flat: true; onClicked: page.selected = "" }
                }
                RowLayout {
                    visible: row.open && row.confirming
                    spacing: 8
                    SettingsButton {
                        text: qsTr("Delete for good")
                        Layout.fillWidth: true
                        contentItem: SettingsLabel { text: parent.text; color: SettingsStyle.error; horizontalAlignment: Text.AlignHCenter; verticalAlignment: Text.AlignVCenter; font.pixelSize: SettingsStyle.fontPx(15); font.weight: Font.DemiBold }
                        onClicked: page.run(["delete", row.modelData.iccid], qsTr("Deleting %1...").arg(page.title(row.modelData)))
                    }
                    SettingsButton { text: qsTr("Keep it"); flat: true; onClicked: page.deleting = "" }
                }
            }
        }
    }
    RowLayout {
        visible: !page.adding
        Layout.fillWidth: true
        spacing: 8
        SettingsButton {
            text: qsTr("Add eSIM")
            highlighted: true
            enabled: !page.busy && !page.modemOff
            Layout.fillWidth: true
            onClicked: { page.selected = ""; page.deleting = ""; page.adding = true; codeField.forceActiveFocus() }
        }
        SettingsButton {
            text: qsTr("Read again")
            enabled: !page.busy
            Layout.fillWidth: true
            onClicked: page.run(["list"], qsTr("Reading the eSIM..."))
        }
    }
}
