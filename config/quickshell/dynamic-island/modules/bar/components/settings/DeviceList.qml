import QtQuick

// Scrollbare Liste der WLAN- und Bluetooth-Auswahl
ListView {
    id: list

    clip: true
    spacing: 2
    // Kein Highlight-Nachfuehren (siehe LauncherPanel.qml)
    highlightFollowsCurrentItem: false
    boundsBehavior: Flickable.StopAtBounds

    WheelHandler {
        acceptedDevices: PointerDevice.Mouse | PointerDevice.TouchPad
        onWheel: event => {
            const angle = event.angleDelta.y + event.angleDelta.x;
            const pixels = event.pixelDelta.y + event.pixelDelta.x;
            const delta = angle !== 0 ? angle / 120 : pixels / 40;
            const max = Math.max(0, list.contentHeight - list.height);
            list.contentY = Math.max(0, Math.min(max, list.contentY - delta * 54));
            event.accepted = true;
        }
    }
}
