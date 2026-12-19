pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io

Singleton {
    id: root

    property list<var> updates: []
    readonly property int count: updates.length
    property bool loading: false
    // Non-empty when the repo check failed (e.g. a repo signature/key problem)
    property string error: ""
    // Non-empty when only the AUR check failed (e.g. offline); repo results still shown
    property string aurError: ""

    // checkupdates only covers the sync repos, so AUR packages (brave-bin,
    // vscode, caelestia-cli, ...) fell behind unseen; Brave's own "Update"
    // pill was the only hint (2026-12-13). yay -Qua covers foreign packages.
    //
    // Process.exited and StdioCollector.streamFinished arrive in no guaranteed
    // order, and the collector's text is only filled in at stream end. Reading
    // out.text in onExited therefore often saw "" -> exit 0 with no lines ->
    // "System is up to date" (2026-11-21, 260+ updates pending). Each check only
    // counts as done once its exit code AND both streams are in.
    property var _repo: null
    property var _aur: null

    function refresh(): void {
        if (repoProc.running || aurProc.running)
            return;
        loading = true;
        _repo = null;
        _aur = null;
        _repoCode = -1;
        _repoOutDone = false;
        _repoErrDone = false;
        _aurCode = -1;
        _aurOutDone = false;
        _aurErrDone = false;
        repoProc.running = true;
        aurProc.running = true;
    }

    function _parse(text: string, source: string): var {
        // format: "name oldVer -> newVer" (yay appends " [age]")
        return text.trim().split("\n").filter(l => l.length > 0).map(line => {
            const parts = line.split(" ");
            return {
                name: parts[0] ?? "",
                oldVer: parts[1] ?? "",
                newVer: parts[3] ?? "",
                source: source
            };
        });
    }

    function _clean(text: string): string {
        return text.replace(/\x1b\[[0-9;]*m/g, "").replace(/^(==>|->|::) (ERROR: |error: )?/gm, "").trim();
    }

    function _maybeFinish(): void {
        if (!_repo || !_aur)
            return;
        root.loading = false;

        // checkupdates exit codes: 0 = updates available, 2 = no updates, anything else = error
        const r = _repo;
        let repoUpdates = [];
        if (r.code === 0 || r.code === 2) {
            root.error = "";
            repoUpdates = _parse(r.out, "repo");
        } else {
            const msg = _clean(r.err || r.out);
            root.error = msg.length > 0 ? msg : `checkupdates failed (exit code ${r.code})`;
        }

        // yay -Qua exits 1 with no output when nothing is outdated, like pacman -Qu;
        // only a non-zero exit WITH something on stderr is a real failure.
        const a = _aur;
        let aurUpdates = [];
        const aurMsg = _clean(a.err);
        if (a.code !== 0 && aurMsg.length > 0) {
            root.aurError = aurMsg;
        } else {
            root.aurError = "";
            aurUpdates = _parse(a.out, "aur");
        }

        root.updates = root.error.length > 0 ? [] : repoUpdates.concat(aurUpdates);
    }

    // Per-check completion state: exit code + both streams.
    property int _repoCode: -1
    property bool _repoOutDone: false
    property bool _repoErrDone: false
    property int _aurCode: -1
    property bool _aurOutDone: false
    property bool _aurErrDone: false

    function _repoMaybeDone(): void {
        if (_repoCode < 0 || !_repoOutDone || !_repoErrDone)
            return;
        _repo = { code: _repoCode, out: repoOut.text, err: repoErr.text };
        _repoCode = -1;
        _maybeFinish();
    }

    function _aurMaybeDone(): void {
        if (_aurCode < 0 || !_aurOutDone || !_aurErrDone)
            return;
        _aur = { code: _aurCode, out: aurOut.text, err: aurErr.text };
        _aurCode = -1;
        _maybeFinish();
    }

    Process {
        id: repoProc

        running: false
        command: ["checkupdates"]

        stdout: StdioCollector {
            id: repoOut
            onStreamFinished: {
                root._repoOutDone = true;
                root._repoMaybeDone();
            }
        }

        stderr: StdioCollector {
            id: repoErr
            onStreamFinished: {
                root._repoErrDone = true;
                root._repoMaybeDone();
            }
        }

        onExited: (exitCode, exitStatus) => {
            root._repoCode = exitCode;
            root._repoMaybeDone();
        }
    }

    Process {
        id: aurProc

        running: false
        // yay is not installed here (only a shell alias to paru, which Process
        // cannot see), so a bare "yay" never started, never exited, and left
        // the widget on "Checking for updates" forever (2026-12-19). Go through
        // sh so a missing helper becomes an exit code + stderr instead.
        // --nodevel: the -git devel check times out on git.outfoxxed.me and
        // would turn every check into an AUR error.
        command: ["sh", "-c", "if command -v paru >/dev/null; then exec paru -Qua --nodevel --color never; elif command -v yay >/dev/null; then exec yay -Qua --color never; else echo 'no AUR helper (paru/yay) found' >&2; exit 127; fi"]

        stdout: StdioCollector {
            id: aurOut
            onStreamFinished: {
                root._aurOutDone = true;
                root._aurMaybeDone();
            }
        }

        stderr: StdioCollector {
            id: aurErr
            onStreamFinished: {
                root._aurErrDone = true;
                root._aurMaybeDone();
            }
        }

        onExited: (exitCode, exitStatus) => {
            root._aurCode = exitCode;
            root._aurMaybeDone();
        }
    }

    // Watchdog: if a check hangs or a Process never reports back, end the
    // spinner with an error instead of showing "Checking" forever.
    Timer {
        running: root.loading
        interval: 180000  // 3 minutes
        onTriggered: {
            const msg = "update check timed out";
            if (!root._repo) {
                repoProc.running = false;
                root._repo = { code: -2, out: "", err: msg };
            }
            if (!root._aur) {
                aurProc.running = false;
                root._aur = { code: 1, out: "", err: msg };
            }
            root._maybeFinish();
        }
    }

    Timer {
        running: true
        repeat: true
        interval: 3600000  // 1 hour
        onTriggered: root.refresh()
    }

    Component.onCompleted: refresh()
}
