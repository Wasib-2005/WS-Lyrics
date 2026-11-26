import QtQuick
import org.kde.plasma.plasmoid
import "bridge"
import "components"

WallpaperItem {
    id: lockRoot

    Component.onCompleted: {
        var bridgeDir = Qt.resolvedUrl("bridge").toString();
        bridgeDir = decodeURIComponent(bridgeDir.replace(/^file:\/\//, ""));
        LockBridge.pluginDir = bridgeDir;
        LockBridge.setBackendPort(lockRoot.configuration.BackendPort || 47321);
        LockBridge.visualizerActive = Boolean(lockRoot.configuration.ShowVisualizer);
        LockBridge.listenAlways = Boolean(lockRoot.configuration.VisualizerAlwaysListen);
        LockBridge.ignoredApps = String(lockRoot.configuration.IgnoredApps || "");
        LockBridge.forceRefresh();
    }

    Connections {
        target: lockRoot.configuration
        ignoreUnknownSignals: true
        function onShowVisualizerChanged() {
            LockBridge.visualizerActive = Boolean(lockRoot.configuration.ShowVisualizer);
        }
        function onVisualizerAlwaysListenChanged() {
            LockBridge.listenAlways = Boolean(lockRoot.configuration.VisualizerAlwaysListen);
        }
        function onBackendPortChanged() {
            LockBridge.setBackendPort(lockRoot.configuration.BackendPort || 47321);
        }
        function onIgnoredAppsChanged() {
            LockBridge.ignoredApps = String(lockRoot.configuration.IgnoredApps || "");
        }
    }

    LockScreenScene {
        anchors.fill: parent
        cfg: lockRoot.configuration
        bridge: LockBridge
    }
}
