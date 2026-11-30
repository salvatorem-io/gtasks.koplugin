# gtasks.koplugin

A lightweight, Google Tasks-inspired to-do list plugin for **KOReader** with due dates, an interactive monthly calendar, persistent custom tags, global popup reminders while reading, and a **SimpleUI** home screen widget.

## Features
- **4-Step Quick Creation**: Title → Due Date → Popup Reminder → Tag.
- **Interactive Monthly Calendar**: Pick any specific date with `<` and `>` month navigation.
- **Persistent Custom Tags**: Create custom tags (`#College`, `#Shopping`, etc.) and reuse them across tasks.
- **Global Popup Alerts**: Receive on-screen reminders even while reading a book, with one-tap **Mark completed** or **Snooze 1h** actions.
- **SimpleUI Home Widget**: View upcoming tasks, check them off, or tap `[ + Add ]` directly from your home screen.

## Installation

### 1. Install the Main Plugin
1. Download the latest `.zip` from **Releases** (or click **Code → Download ZIP**).
2. Copy the `gtasks.koplugin` folder into your KOReader `plugins/` directory (e.g., `koreader/plugins/gtasks.koplugin/`).

### 2. Install the SimpleUI Home Widget (Optional)
1. Copy `module_gtasks.lua` into your SimpleUI modules folder:
   - If you use **SimpleUI Extra**: `koreader/plugins/simpleui_ext.koplugin/modules/module_gtasks.lua`
   - If you use **SimpleUI**: `koreader/plugins/simpleui.koplugin/modules/module_gtasks.lua`
2. Restart KOReader.
3. Go to **Tools → Simple UI → Settings → Home Screen → Arrange Modules** and enable **Pending Tasks**.
