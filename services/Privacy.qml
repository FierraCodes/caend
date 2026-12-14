pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Services.Pipewire

// Mic, camera and screen share use, read from PipeWire links (event driven, no polling).
// Something capturing shows up as a link from a capture node to an app's input stream.
Singleton {
    id: root

    // Filter chains and loopbacks (noise suppression, echo cancel) carry node.link-group and read
    // the mic all the time; the app recording from their virtual source is still caught
    readonly property var micLinks: Pipewire.linkGroups.values.filter(g => [PwNodeType.AudioSource, PwNodeType.AudioDuplex].includes(g.source?.type) && g.target?.type === PwNodeType.AudioInStream && !g.target.properties["node.link-group"])
    readonly property var videoLinks: Pipewire.linkGroups.values.filter(g => g.source?.type === PwNodeType.VideoSource && g.target)
    readonly property var cameraLinks: videoLinks.filter(g => isCamera(g.source))
    readonly property var screenLinks: videoLinks.filter(g => !isCamera(g.source))

    readonly property bool micActive: micLinks.length > 0
    readonly property bool cameraActive: cameraLinks.length > 0
    readonly property bool screenActive: screenLinks.length > 0
    readonly property bool active: micActive || cameraActive || screenActive

    readonly property list<string> micApps: appNames(micLinks)
    readonly property list<string> cameraApps: appNames(cameraLinks)
    readonly property list<string> screenApps: appNames(screenLinks)

    // Webcams are device nodes from WirePlumber's v4l2/libcamera monitors; any other video
    // source (xdg-desktop-portal on Hyprland, niri's own screencast) is a screen share.
    // The name check covers the moment before the node's properties are bound.
    function isCamera(node: PwNode): bool {
        return /^(v4l2|libcamera)_/.test(node.name) || !!node.properties["device.api"];
    }

    function appNames(links: var): list<string> {
        const names = links.map(g => g.target.properties["application.name"] || g.target.description || g.target.name);
        return [...new Set(names)];
    }

    // properties are only filled in for bound nodes. Built from the raw links, not micLinks,
    // because micLinks needs the target's properties to decide.
    PwObjectTracker {
        objects: Pipewire.linkGroups.values.filter(g => g.source?.type === PwNodeType.VideoSource || g.target?.type === PwNodeType.AudioInStream).reduce((objs, g) => objs.concat([g.source, g.target]), []) // V4 has no flatMap
    }
}
