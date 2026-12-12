import Quickshell

PersistentProperties {
    required property ShellScreen modelData

    // Drawer visibilities
    property bool bar
    property bool osd
    property bool session
    property bool launcher
    property bool dashboard
    property bool utilities
    property bool sidebar
    property bool aichat
    // Current page of the left drawer (ai, notes, translator, anime, news)
    property string aichatPage

    // Text the launcher opens with, e.g. the clipboard prefix (set by Shortcuts.openLauncher)
    property string launcherQuery

    // Dashboard state
    property int dashboardTab
    property date dashboardDate: new Date()
}
