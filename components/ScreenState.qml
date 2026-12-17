import Quickshell

PersistentProperties {
    required property ShellScreen modelData

    // Drawer visibilities
    property bool bar
    property bool osd
    property bool session
    property bool dashboard
    property bool utilities
    property bool sidebar
    property bool aichat
    // Current page of the left drawer (ai, notes, translator, anime, news)
    property string aichatPage

    // Dashboard state
    property int dashboardTab
    property date dashboardDate: new Date()
}
