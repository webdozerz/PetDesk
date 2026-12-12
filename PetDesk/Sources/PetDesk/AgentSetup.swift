import Foundation

/// A ready prompt the user pastes into Claude Code, Codex or another agent,
/// so the agent connects itself to PetDesk instead of the user editing config files.
enum AgentSetup {
    /// Claude Code hooks: one `open -g petdesk://…` per event, keyed by the session id from the hook's JSON.
    static var claudeHooks: String {
        func command(_ state: String) -> String {
            #"sid=$(sed -n 's/.*"session_id" *: *"\([^"]*\)".*/\1/p' | head -n1); "#
                + #"open -g "petdesk://agent?source=claude&state=\#(state)&id=$sid" >/dev/null 2>&1 || true"#
        }
        func entry(_ state: String, matcher: String? = nil) -> [[String: Any]] {
            var e: [String: Any] = ["hooks": [["type": "command", "command": command(state), "timeout": 5]]]
            if let matcher { e["matcher"] = matcher }
            return [e]
        }
        let hooks: [String: Any] = ["hooks": [
            "UserPromptSubmit": entry("working"),
            "PostToolUse": entry("working", matcher: "*"),
            "PermissionRequest": entry("waiting", matcher: "*"),
            "Notification": entry("waiting"),
            "Stop": entry("done"),
            "SessionEnd": entry("end"),
        ]]
        let data = try? JSONSerialization.data(withJSONObject: hooks, options: [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes])
        return data.flatMap { String(data: $0, encoding: .utf8) } ?? ""
    }

    /// The prompt in the language the app is shown in: Russian or English.
    static var prompt: String {
        Bundle.main.preferredLocalizations.first == "ru" ? russianPrompt : englishPrompt
    }

    private static var russianPrompt: String {
        """
        Подключи себя (агента, в котором я сейчас с тобой говорю) к PetDesk — питомцу на рабочем столе macOS. Сделай всё сам: я не хочу править файлы настроек руками.

        ## Что такое PetDesk и как он получает статус

        Над питомцем появляется облачко: «…» — агент работает, «?» — агент ждёт моего ответа или разрешения, «✓» — агент закончил. Статус передаётся командой (сеть не нужна):

        ```sh
        open -g "petdesk://agent?source=<имя агента>&id=<id сессии>&state=<состояние>" >/dev/null 2>&1 || true
        ```

        - `state`: `working` — начал работу или продолжает после инструмента; `waiting` — ждёт моего ответа или разрешения; `done` — закончил ответ; `end` — сессия закрыта.
        - `id` — идентификатор сессии, чтобы параллельные сессии не путались. Если агент его не передаёт, параметр можно опустить.
        - Хвост `>/dev/null 2>&1 || true` обязателен: команда должна молча завершаться успешно, даже если PetDesk не запущен или не установлен, и никогда не мешать работе агента.

        ## Порядок действий

        1. Определи, какой ты агент, и найди файл его глобальных настроек хуков или уведомлений (ниже — готовые настройки для Claude Code и Codex CLI). Для другого агента найди механизм хуков в его официальной документации. Если хуков нет, скажи мне об этом и ничего не придумывай.
        2. Сделай резервную копию файла рядом с ним, с суффиксом `.bak-petdesk`. Если такая копия уже есть, не перезаписывай её: в ней исходные настройки.
        3. Добавь хуки PetDesk, не удаляя и не меняя ничего существующего. Файл может быть большим, поэтому меняй его скриптом (например, на Python), а не правкой текста вручную: прочитай, добавь, запиши с тем же отступом и порядком ключей.
           - Хук PetDesk — это любой хук, в команде которого есть подстрока `petdesk://`.
           - Если у события уже есть хуки, добавь хук PetDesk отдельной новой группой в конец списка этого события; в чужие группы его не вставляй.
           - Если хуки PetDesk уже есть, замени только их на новые и не создавай дублей: повторный запуск должен давать тот же файл.
           - Команды бери ровно такими, как в примерах ниже. В JSON-примере они уже экранированы по правилам JSON; при записи через JSON-библиотеку используй разобранную строку, а не экранируй её ещё раз.
        4. Убедись, что файл остался валидным (JSON или TOML) и что в нём изменились только хуки PetDesk: сравни с резервной копией.
        5. Проверь связь: выполни `open -g "petdesk://agent?source=test&id=petdesk-check&state=done"` — у питомца должна появиться зелёная галочка; затем `open -g "petdesk://agent?source=test&id=petdesk-check&state=end"`, чтобы её убрать. Если команда `open` сообщает, что для `petdesk://` нет приложения, скажи мне запустить PetDesk.
        6. Коротко расскажи, что изменил и где лежит резервная копия. Предупреди, что хуки точно заработают в новых сессиях агента, а уже открытые, возможно, придётся перезапустить.

        ## Claude Code

        Файл: `~/.claude/settings.json`, раздел `"hooks"`. Хук получает JSON на stdin; id сессии — поле `session_id`, команда ниже достаёт его сама. Объедини с существующим разделом `"hooks"` по событиям:

        ```json
        \(claudeHooks)
        ```

        ## Codex CLI

        Файл: `~/.codex/config.toml`, ключ `notify` верхнего уровня. Codex вызывает его в конце каждого хода, поэтому здесь доступно только состояние `done`:

        ```toml
        notify = ["sh", "-c", "open -g 'petdesk://agent?source=codex&state=done' >/dev/null 2>&1 || true"]
        ```

        `notify` может быть только один. Если он уже задан, не перезаписывай его: сделай скрипт-обёртку, который вызывает и прежнюю команду (с теми же аргументами), и PetDesk, и укажи в `notify` её.

        ## Другие агенты (Cursor, Gemini CLI, Windsurf, Cline и т. д.)

        Сопоставь события агента с состояниями так: отправка моего запроса → `working`; после вызова инструмента → `working`; запрос разрешения или ожидание моего ответа → `waiting`; конец ответа → `done`; конец сессии → `end`. В `source` укажи имя агента, в `id` — идентификатор сессии, если хук его получает.
        """
    }

    private static var englishPrompt: String {
        """
        Connect yourself (the agent I am talking to right now) to PetDesk, a desktop pet for macOS. Do everything yourself: I don't want to edit config files by hand.

        ## What PetDesk is and how it gets the status

        A bubble appears above the pet: "…" means the agent is working, "?" means the agent is waiting for my answer or permission, "✓" means the agent is done. The status is sent with a command (no network needed):

        ```sh
        open -g "petdesk://agent?source=<agent name>&id=<session id>&state=<state>" >/dev/null 2>&1 || true
        ```

        - `state`: `working` — started or keeps working after a tool call; `waiting` — waiting for my answer or permission; `done` — finished the reply; `end` — the session is closed.
        - `id` — the session id, so parallel sessions don't get mixed up. If the agent doesn't provide one, leave the parameter out.
        - The `>/dev/null 2>&1 || true` tail is required: the command must always succeed silently, even when PetDesk is not running or not installed, and must never get in the agent's way.

        ## Steps

        1. Work out which agent you are and find its global hooks or notifications config file (ready-made settings for Claude Code and Codex CLI are below). For any other agent, find its hook mechanism in its official documentation. If it has no hooks, tell me so and don't make anything up.
        2. Back up the file next to it with the `.bak-petdesk` suffix. If such a backup already exists, don't overwrite it: it holds the original settings.
        3. Add the PetDesk hooks without removing or changing anything that is already there. The file may be large, so change it with a script (Python, for example) rather than by editing text by hand: read it, add the hooks, write it back with the same indentation and key order.
           - A PetDesk hook is any hook whose command contains `petdesk://`.
           - If an event already has hooks, add the PetDesk hook as a separate new group at the end of that event's list; don't put it into other groups.
           - If PetDesk hooks are already there, replace only them and don't create duplicates: running this again must produce the same file.
           - Use the commands exactly as in the examples below. In the JSON example they are already escaped by JSON rules; when writing through a JSON library, use the parsed string and don't escape it again.
        4. Make sure the file is still valid (JSON or TOML) and that only the PetDesk hooks changed: compare it with the backup.
        5. Check the connection: run `open -g "petdesk://agent?source=test&id=petdesk-check&state=done"` — a green check mark should appear above the pet; then run `open -g "petdesk://agent?source=test&id=petdesk-check&state=end"` to remove it. If `open` says there is no application for `petdesk://`, tell me to launch PetDesk.
        6. Briefly tell me what you changed and where the backup is. Warn me that the hooks will work in new agent sessions for sure, while sessions that are already open may need a restart.

        ## Claude Code

        File: `~/.claude/settings.json`, the `"hooks"` section. A hook gets JSON on stdin; the session id is the `session_id` field, and the command below extracts it itself. Merge with the existing `"hooks"` section event by event:

        ```json
        \(claudeHooks)
        ```

        ## Codex CLI

        File: `~/.codex/config.toml`, the top-level `notify` key. Codex calls it at the end of every turn, so only the `done` state is available here:

        ```toml
        notify = ["sh", "-c", "open -g 'petdesk://agent?source=codex&state=done' >/dev/null 2>&1 || true"]
        ```

        There can be only one `notify`. If it is already set, don't overwrite it: write a wrapper script that calls both the previous command (with the same arguments) and PetDesk, and point `notify` at it.

        ## Other agents (Cursor, Gemini CLI, Windsurf, Cline, etc.)

        Map the agent's events to states like this: my request is sent → `working`; after a tool call → `working`; a permission request or waiting for my answer → `waiting`; end of the reply → `done`; end of the session → `end`. Put the agent name in `source` and the session id in `id` if the hook receives it.
        """
    }
}
