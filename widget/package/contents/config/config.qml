import QtQuick
import org.kde.plasma.configuration

ConfigModel {
    ConfigCategory {
        name: i18n("Appearance & Themes")
        icon: "preferences-desktop-theme-symbolic"
        source: "configAppearance.qml"
    }
    ConfigCategory {
        name: i18n("Visual Effects")
        icon: "applications-graphics-symbolic"
        source: "configEffects.qml"
    }
    ConfigCategory {
        name: i18n("Panel & Layout")
        icon: "view-quilt-symbolic"
        source: "configLayout.qml"
    }
    ConfigCategory {
        name: i18n("Sources & YouTube")
        icon: "media-playback-start-symbolic"
        source: "configSources.qml"
    }
    ConfigCategory {
        name: i18n("Players & Behavior")
        icon: "preferences-system-symbolic"
        source: "configBehavior.qml"
    }
}
