import Foundation

/// A finished command, build, test run or deploy: `petdesk://task?status=ok|fail&name=…&seconds=…`.
struct TaskResult: Equatable {
    var ok: Bool
    var name: String
    var seconds: Int?

    static func parse(_ url: URL) -> TaskResult? {
        guard url.scheme?.lowercased() == "petdesk",
              let parts = URLComponents(url: url, resolvingAgainstBaseURL: false),
              (parts.host ?? "").lowercased() == "task" else { return nil }
        var query: [String: String] = [:]
        for item in parts.queryItems ?? [] { query[item.name.lowercased()] = item.value ?? "" }
        // Accept both petdesk://task?status=ok and petdesk://task/ok.
        let word = (query["status"] ?? url.pathComponents.dropFirst().first ?? "").lowercased()
        let ok: Bool
        switch word {
        case "ok", "success", "passed", "pass", "done", "0": ok = true
        case "fail", "failed", "failure", "error", "err": ok = false
        default:
            // A bare exit code: anything but 0 is a failure.
            guard let code = Int(word) else { return nil }
            ok = code == 0
        }
        let name = (query["name"] ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        return TaskResult(ok: ok, name: String(name.prefix(24)), seconds: query["seconds"].flatMap { Int($0) })
    }
}

/// Shell snippets the user pastes into their shell config: after a command that ran for a while,
/// the shell tells the pet whether it succeeded. Only the command's first word is sent, never its arguments.
enum TerminalHook {
    static let minSeconds = 30

    /// Long sessions that are not "tasks": finishing them is not news.
    static let ignored = "vim nvim vi nano emacs less more man top htop btop ssh mosh tmux screen claude codex"

    static let zsh = #"""
    # PetDesk: the pet reacts when a command that ran 30+ seconds finishes.
    # PETDESK_MIN_SECONDS changes the threshold, PETDESK_IGNORE lists commands to skip.
    zmodload zsh/datetime
    autoload -Uz add-zsh-hook
    typeset -g _petdesk_start=0 _petdesk_cmd=""
    _petdesk_preexec() { _petdesk_start=$EPOCHSECONDS; _petdesk_cmd=${${(z)1}[1]:t}; }
    _petdesk_precmd() {
      local code=$? took
      (( _petdesk_start )) || return 0
      took=$(( EPOCHSECONDS - _petdesk_start )); _petdesk_start=0
      (( took >= ${PETDESK_MIN_SECONDS:-\#(minSeconds)} )) || return 0
      (( code == 130 )) && return 0   # stopped with Ctrl+C
      local name=${_petdesk_cmd//[^A-Za-z0-9._-]/}
      [[ " ${PETDESK_IGNORE:-\#(ignored)} " == *" $name "* ]] && return 0
      local st=ok; (( code )) && st=fail
      open -g "petdesk://task?status=$st&seconds=$took&name=$name" >/dev/null 2>&1 &!
    }
    add-zsh-hook preexec _petdesk_preexec
    add-zsh-hook precmd _petdesk_precmd
    """#

    /// Works with the bash 3.2 that ships with macOS: no EPOCHSECONDS, so $SECONDS; no preexec,
    /// so a DEBUG trap armed once per prompt. With bash-preexec installed, uses its hooks instead.
    static let bash = #"""
    # PetDesk: the pet reacts when a command that ran 30+ seconds finishes.
    # PETDESK_MIN_SECONDS changes the threshold, PETDESK_IGNORE lists commands to skip.
    _petdesk_running=0 _petdesk_armed=0 _petdesk_start=0 _petdesk_cmd=""
    _petdesk_preexec() {
      [ "$_petdesk_armed" = 1 ] || return 0
      _petdesk_armed=0 _petdesk_running=1 _petdesk_start=$SECONDS
      local c=${1:-$BASH_COMMAND}
      c=${c#"${c%%[![:space:]]*}"}
      # Skip leading VAR=value assignments.
      while [[ ${c%% *} == *=* && $c == *" "* ]]; do c=${c#* }; c=${c#"${c%%[![:space:]]*}"}; done
      c=${c%% *}
      _petdesk_cmd=${c##*/}
    }
    _petdesk_precmd() {
      local code=$? took name st=ok
      [ "$_petdesk_running" = 1 ] || return 0
      _petdesk_running=0
      took=$(( SECONDS - _petdesk_start ))
      [ "$took" -ge "${PETDESK_MIN_SECONDS:-\#(minSeconds)}" ] || return 0
      [ "$code" = 130 ] && return 0   # stopped with Ctrl+C
      name=${_petdesk_cmd//[^A-Za-z0-9._-]/}
      [[ " ${PETDESK_IGNORE:-\#(ignored)} " == *" $name "* ]] && return 0
      [ "$code" = 0 ] || st=fail
      ( open -g "petdesk://task?status=$st&seconds=$took&name=$name" >/dev/null 2>&1 & )
    }
    _petdesk_arm() { _petdesk_armed=1; }
    if declare -p preexec_functions >/dev/null 2>&1; then
      preexec_functions+=(_petdesk_arm_and_start)
      _petdesk_arm_and_start() { _petdesk_armed=1; _petdesk_preexec "$1"; }
      precmd_functions=(_petdesk_precmd "${precmd_functions[@]}")
    else
      PROMPT_COMMAND="_petdesk_precmd${PROMPT_COMMAND:+;$PROMPT_COMMAND};_petdesk_arm"
      trap '_petdesk_preexec' DEBUG
    fi
    """#

    static let fish = #"""
    # PetDesk: the pet reacts when a command that ran 30+ seconds finishes.
    # PETDESK_MIN_SECONDS changes the threshold, PETDESK_IGNORE lists commands to skip.
    function _petdesk_postexec --on-event fish_postexec
        set -l code $status
        set -l min \#(minSeconds)
        set -q PETDESK_MIN_SECONDS; and set min $PETDESK_MIN_SECONDS
        set -l took (math --scale=0 "$CMD_DURATION / 1000")
        test $took -ge $min; or return 0
        test $code -eq 130; and return 0   # stopped with Ctrl+C
        set -l name (string split -f1 ' ' -- (string trim -- $argv[1]))
        set name (string replace -ra '.*/' '' -- $name)
        set name (string replace -ra '[^A-Za-z0-9._-]' '' -- $name)
        set -l ignore \#(ignored)
        set -q PETDESK_IGNORE; and set ignore (string split ' ' -- $PETDESK_IGNORE)
        contains -- $name $ignore; and return 0
        set -l st ok
        test $code -ne 0; and set st fail
        open -g "petdesk://task?status=$st&seconds=$took&name=$name" >/dev/null 2>&1 &
        disown 2>/dev/null
    end
    """#
}
