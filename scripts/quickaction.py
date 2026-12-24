"""Writes the "Dictate" Quick Action: quickaction.py [folder] [message]"""
import pathlib, plistlib, sys, uuid

folder = pathlib.Path(sys.argv[1] if len(sys.argv) > 1 else "~/Library/Services").expanduser()
message = sys.argv[2] if len(sys.argv) > 2 else "toggle"
# Tell the running app, or start it and begin recording.
script = f"""printf '{{"type":"{message}"}}' | /usr/bin/nc -U "$HOME/.claude-dictate/sock" 2>/dev/null ||
  /usr/bin/open -gj "$HOME/Applications/Claude Dictate.app" --args --{message}"""

contents = folder / "Dictate.workflow" / "Contents"
contents.mkdir(parents=True, exist_ok=True)
(contents / "Info.plist").write_bytes(plistlib.dumps({
    "NSServices": [{
        "NSMenuItem": {"default": "Dictate"},
        "NSMessage": "runWorkflowAsService",
        "NSIconName": "NSTouchBarAudioInputTemplate",
        "NSBackgroundColorName": "background",
    }]
}))
uid = lambda: str(uuid.uuid4()).upper()
(contents / "document.wflow").write_bytes(plistlib.dumps({
    "AMApplicationBuild": "523", "AMApplicationVersion": "2.10", "AMDocumentVersion": "2",
    "actions": [{
        "action": {
            "AMAccepts": {"Container": "List", "Optional": True, "Types": ["com.apple.cocoa.string"]},
            "AMActionVersion": "2.0.3", "AMApplication": ["Automator"],
            "AMParameterProperties": {k: {} for k in ("COMMAND_STRING", "CheckedForUserDefaultShell", "inputMethod", "shell", "source")},
            "AMProvides": {"Container": "List", "Types": ["com.apple.cocoa.string"]},
            "ActionBundlePath": "/System/Library/Automator/Run Shell Script.action",
            "ActionName": "Run Shell Script",
            "ActionParameters": {"COMMAND_STRING": script, "CheckedForUserDefaultShell": True, "inputMethod": 0, "shell": "/bin/sh", "source": ""},
            "BundleIdentifier": "com.apple.RunShellScript", "CFBundleVersion": "2.0.3",
            "CanShowSelectedItemsWhenRun": False, "CanShowWhenRun": True,
            "Category": ["AMCategoryUtilities"], "Class Name": "RunShellScriptAction",
            "InputUUID": uid(), "OutputUUID": uid(), "UUID": uid(),
            "UnlocalizedApplications": ["Automator"], "arguments": {}, "isViewVisible": 1,
        },
        "isViewVisible": 1,
    }],
    "connectors": {},
    "workflowMetaData": {
        "backgroundColorName": "background", "customImageFileData": b"",
        "processesInput": False, "serviceApplicationBundleID": "", "serviceApplicationPath": "",
        "serviceInputTypeIdentifier": "com.apple.Automator.nothing",
        "serviceOutputTypeIdentifier": "com.apple.Automator.nothing",
        "presentationMode": 15, "systemImageName": "NSTouchBarAudioInputTemplate", "useAutomaticInputType": False,
        "workflowTypeIdentifier": "com.apple.Automator.servicesMenu",
    },
}))
print(contents.parent)

# Quick Actions stay out of the Touch Bar's list until they are switched on there, as the tick box in
# System Settings > Extensions > Touch Bar does. List only places Dictate supports: with any other
# (such as FinderPreview), macOS ignores the whole entry. Other actions' settings are kept.
if len(sys.argv) == 1:
    import subprocess
    subprocess.run(["defaults", "write", "pbs", "NSServicesStatus", "-dict-add",
                    "'(null) - Dictate - runWorkflowAsService'",
                    "<dict><key>presentation_modes</key><dict>" +
                    "".join(f"<key>{place}</key><true/>" for place in ("ContextMenu", "ServicesMenu", "TouchBar")) +
                    "</dict></dict>"], check=True)
