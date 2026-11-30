local WidgetContainer = require("ui/widget/container/widgetcontainer")
local FrameContainer = require("ui/widget/container/framecontainer")
local VerticalGroup = require("ui/widget/verticalgroup")
local HorizontalGroup = require("ui/widget/horizontalgroup")
local HorizontalSpan = require("ui/widget/horizontalspan")
local TextWidget = require("ui/widget/textwidget")
local InputContainer = require("ui/widget/container/inputcontainer")
local GestureRange = require("ui/gesturerange")
local Geom = require("ui/geometry")
local Font = require("ui/font")
local Size = require("ui/size")
local Blitbuffer = require("ffi/blitbuffer")
local LuaSettings = require("luasettings")
local DataStorage = require("datastorage")
local Menu = require("ui/widget/menu")
local InputDialog = require("ui/widget/inputdialog")
local ButtonDialog = require("ui/widget/buttondialog")
local ConfirmBox = require("ui/widget/confirmbox")
local UIManager = require("ui/uimanager")
local Event = require("ui/event")
local _ = require("gettext")

local GTasks = WidgetContainer:extend{
    name = "gtasks",
    is_doc_only = false,
}

local function getSettings()
    return LuaSettings:open(DataStorage:getSettingsDir() .. "/gtasks_data.lua")
end

function GTasks.getSavedTags()
    local settings = getSettings()
    local saved = settings:readSetting("custom_tags")
    if not saved or #saved == 0 then
        saved = { "General", "Reading", "Work", "Personal" }
        settings:saveSetting("custom_tags", saved)
        settings:flush()
    end
    return saved
end

function GTasks.addCustomTag(new_tag)
    local clean = new_tag:gsub("^#+", ""):match("^%s*(.-)%s*$")
    if not clean or clean == "" then return nil end
    local tags = GTasks.getSavedTags()
    for _, existing in ipairs(tags) do
        if existing:lower() == clean:lower() then
            return existing
        end
    end
    table.insert(tags, clean)
    local settings = getSettings()
    settings:saveSetting("custom_tags", tags)
    settings:flush()
    return clean
end

function GTasks.saveAll(tasks)
    local settings = getSettings()
    settings:saveSetting("tasks", tasks)
    settings:flush()
    UIManager:broadcastEvent(Event:new("SimpleUIRefresh"))
    UIManager:setDirty("all", "ui")
end

function GTasks.showMiniCalendar(year, month, on_select_date)
    local month_names = {
        "January", "February", "March", "April", "May", "June",
        "July", "August", "September", "October", "November", "December"
    }
    local first_ts = os.time{ year = year, month = month, day = 1, hour = 12 }
    local first_wday = tonumber(os.date("%w", first_ts))
    local next_m = month == 12 and 1 or (month + 1)
    local next_y = month == 12 and (year + 1) or year
    local days_in_month = tonumber(os.date("%d", os.time{ year = next_y, month = next_m, day = 0, hour = 12 }))

    local cal_dlg
    local grid = {}

    table.insert(grid, {
        {
            text = "<",
            callback = function()
                UIManager:close(cal_dlg)
                local py = month == 1 and (year - 1) or year
                local pm = month == 1 and 12 or (month - 1)
                GTasks.showMiniCalendar(py, pm, on_select_date)
            end,
        },
        { text = month_names[month] .. " " .. tostring(year), enabled = false },
        {
            text = ">",
            callback = function()
                UIManager:close(cal_dlg)
                GTasks.showMiniCalendar(next_y, next_m, on_select_date)
            end,
        },
    })

    table.insert(grid, {
        { text = "Su", enabled = false },
        { text = "Mo", enabled = false },
        { text = "Tu", enabled = false },
        { text = "We", enabled = false },
        { text = "Th", enabled = false },
        { text = "Fr", enabled = false },
        { text = "Sa", enabled = false },
    })

    local row = {}
    for _ = 1, first_wday do
        table.insert(row, { text = " ", enabled = false })
    end
    for d = 1, days_in_month do
        local date_str = string.format("%04d-%02d-%02d", year, month, d)
        table.insert(row, {
            text = tostring(d),
            callback = function()
                UIManager:close(cal_dlg)
                on_select_date(date_str)
            end,
        })
        if #row == 7 then
            table.insert(grid, row)
            row = {}
        end
    end
    if #row > 0 then
        while #row < 7 do
            table.insert(row, { text = " ", enabled = false })
        end
        table.insert(grid, row)
    end

    table.insert(grid, {{
        text = _("Cancel"),
        callback = function() UIManager:close(cal_dlg) end,
    }})

    cal_dlg = ButtonDialog:new{ title = _("Select a day"), buttons = grid }
    UIManager:show(cal_dlg)
end
local function parseDateToTimestamp(date_str, hour, min)
    if not date_str then return nil end
    local y, m, d = date_str:match("^(%d%d%d%d)%-(%d%d)%-(%d%d)$")
    if not y then return nil end
    return os.time{
        year = tonumber(y),
        month = tonumber(m),
        day = tonumber(d),
        hour = hour or 9,
        min = min or 0,
        sec = 0,
    }
end

function GTasks.startCreateFlow(on_done_callback)
    local input_dlg
    input_dlg = InputDialog:new{
        title = _("1/4: What task do you want to add?"),
        input_hint = _("e.g. Read chapter 5"),
        buttons = {{
            {
                text = _("Cancel"),
                id = "close",
                callback = function() UIManager:close(input_dlg) end,
            },
            {
                text = _("Next →"),
                is_enter_default = true,
                callback = function()
                    local title = input_dlg:getInputText()
                    UIManager:close(input_dlg)
                    if title and title ~= "" then
                        GTasks.pickDateStep(title, on_done_callback)
                    end
                end,
            },
        }},
    }
    UIManager:show(input_dlg)
    input_dlg:onShowKeyboard()
end

function GTasks.pickDateStep(title, on_done_callback)
    local now = os.time()
    local today = os.date("%Y-%m-%d", now)
    local tomorrow = os.date("%Y-%m-%d", now + 86400)
    local next_week = os.date("%Y-%m-%d", now + 86400 * 7)

    local date_dlg
    local function choose(d)
        UIManager:close(date_dlg)
        GTasks.pickReminderStep(title, d, on_done_callback)
    end

    date_dlg = ButtonDialog:new{
        title = _("2/4: Due date"),
        buttons = {
            {{ text = _("Today (") .. today .. ")", callback = function() choose(today) end }},
            {{ text = _("Tomorrow (") .. tomorrow .. ")", callback = function() choose(tomorrow) end }},
            {{ text = _("+7 days (") .. next_week .. ")", callback = function() choose(next_week) end }},
            {{
                text = _("📅 Pick from calendar..."),
                callback = function()
                    UIManager:close(date_dlg)
                    local y = tonumber(os.date("%Y", now))
                    local m = tonumber(os.date("%m", now))
                    GTasks.showMiniCalendar(y, m, function(picked_date)
                        GTasks.pickReminderStep(title, picked_date, on_done_callback)
                    end)
                end,
            }},
            {{ text = _("No due date"), callback = function() choose(nil) end }},
        },
    }
    UIManager:show(date_dlg)
end

function GTasks.pickReminderStep(title, due_date, on_done_callback)
    local rem_dlg
    local function nextStep(remind_ts)
        if rem_dlg then UIManager:close(rem_dlg) end
        GTasks.pickTagStep(title, due_date, remind_ts, on_done_callback)
    end

    local buttons = {
        {{ text = _("🔕 No reminder"), callback = function() nextStep(nil) end }},
        {{ text = _("⏰ In 1 hour"), callback = function() nextStep(os.time() + 3600) end }},
    }

    if due_date then
        table.insert(buttons, {{
            text = _("🔔 On due date at 09:00"),
            callback = function() nextStep(parseDateToTimestamp(due_date, 9, 0)) end,
        }})
        table.insert(buttons, {{
            text = _("📅 1 day before at 09:00"),
            callback = function()
                local ts = parseDateToTimestamp(due_date, 9, 0)
                nextStep(ts and (ts - 86400) or nil)
            end,
        }})
        table.insert(buttons, {{
            text = _("🕒 Pick exact time on due date..."),
            callback = function()
                UIManager:close(rem_dlg)
                local time_dlg
                time_dlg = InputDialog:new{
                    title = _("Reminder time (HH:MM 24h)"),
                    input = "18:00",
                    input_hint = "e.g. 08:30 or 20:15",
                    buttons = {{
                        {
                            text = _("Cancel"),
                            id = "close",
                            callback = function()
                                UIManager:close(time_dlg)
                                GTasks.pickReminderStep(title, due_date, on_done_callback)
                            end,
                        },
                        {
                            text = _("Save time"),
                            is_enter_default = true,
                            callback = function()
                                local txt = time_dlg:getInputText() or ""
                                UIManager:close(time_dlg)
                                local hh, mm = txt:match("^(%d%d?):(%d%d)$")
                                if hh and mm then
                                    nextStep(parseDateToTimestamp(due_date, tonumber(hh), tonumber(mm)))
                                else
                                    nextStep(parseDateToTimestamp(due_date, 9, 0))
                                end
                            end,
                        },
                    }},
                }
                UIManager:show(time_dlg)
                time_dlg:onShowKeyboard()
            end,
        }})
    end

    rem_dlg = ButtonDialog:new{
        title = _("3/4: When do you want the popup alert?"),
        buttons = buttons,
    }
    UIManager:show(rem_dlg)
end
function GTasks.pickTagStep(title, due_date, remind_ts, on_done_callback)
    local tag_dlg
    local function finish(tag_name)
        if tag_dlg then UIManager:close(tag_dlg) end
        local settings = getSettings()
        local tasks = settings:readSetting("tasks", {})
        table.insert(tasks, {
            id = os.time(),
            title = title,
            due_date = due_date,
            remind_at = remind_ts,
            reminded = false,
            tag = tag_name,
            completed = false,
        })
        GTasks.saveAll(tasks)
        GTasks.scheduleNextReminder()
        if on_done_callback then on_done_callback() end
    end

    local tag_buttons = {}
    local saved_tags = GTasks.getSavedTags()
    for _, tname in ipairs(saved_tags) do
        table.insert(tag_buttons, {{
            text = "#" .. tname,
            callback = function() finish(tname) end,
        }})
    end

    table.insert(tag_buttons, {{
        text = _("+ New tag..."),
        callback = function()
            UIManager:close(tag_dlg)
            local new_tag_dlg
            new_tag_dlg = InputDialog:new{
                title = _("New tag name"),
                input_hint = _("e.g. College, Shopping"),
                buttons = {{
                    {
                        text = _("Cancel"),
                        id = "close",
                        callback = function()
                            UIManager:close(new_tag_dlg)
                            GTasks.pickTagStep(title, due_date, remind_ts, on_done_callback)
                        end,
                    },
                    {
                        text = _("Save & use"),
                        is_enter_default = true,
                        callback = function()
                            local raw = new_tag_dlg:getInputText()
                            UIManager:close(new_tag_dlg)
                            local created = GTasks.addCustomTag(raw or "")
                            if created then
                                finish(created)
                            else
                                GTasks.pickTagStep(title, due_date, remind_ts, on_done_callback)
                            end
                        end,
                    },
                }},
            }
            UIManager:show(new_tag_dlg)
            new_tag_dlg:onShowKeyboard()
        end,
    }})

    tag_dlg = ButtonDialog:new{
        title = _("4/4: Choose tag"),
        buttons = tag_buttons,
    }
    UIManager:show(tag_dlg)
end

function GTasks.showPopupAlert(target_task)
    local due_txt = target_task.due_date and ("\nDue date: " .. target_task.due_date) or ""
    local msg = string.format("🔔 TASK REMINDER\n\n%s%s\nTag: #%s",
        target_task.title,
        due_txt,
        target_task.tag or "General"
    )

    UIManager:show(ConfirmBox:new{
        text = msg,
        ok_text = _("✓ Mark completed"),
        cancel_text = _("Snooze 1h"),
        ok_callback = function()
            local settings = getSettings()
            local tasks = settings:readSetting("tasks", {})
            for _, t in ipairs(tasks) do
                if t.id == target_task.id then
                    t.completed = true
                    t.reminded = true
                    break
                end
            end
            GTasks.saveAll(tasks)
            GTasks.scheduleNextReminder()
        end,
        cancel_callback = function()
            local settings = getSettings()
            local tasks = settings:readSetting("tasks", {})
            for _, t in ipairs(tasks) do
                if t.id == target_task.id then
                    t.remind_at = os.time() + 3600
                    t.reminded = false
                    break
                end
            end
            GTasks.saveAll(tasks)
            GTasks.scheduleNextReminder()
        end,
    })
end

function GTasks.checkAndTriggerReminders()
    local now = os.time()
    local settings = getSettings()
    local tasks = settings:readSetting("tasks", {})
    local changed = false
    local next_delay = nil

    for _, task in ipairs(tasks) do
        if not task.completed and task.remind_at and not task.reminded then
            if task.remind_at <= now then
                task.reminded = true
                changed = true
                GTasks.showPopupAlert(task)
            else
                local diff = task.remind_at - now
                if not next_delay or diff < next_delay then
                    next_delay = diff
                end
            end
        end
    end

    if changed then
        settings:saveSetting("tasks", tasks)
        settings:flush()
    end

    if next_delay then
        UIManager:unschedule(GTasks.checkAndTriggerReminders)
        UIManager:scheduleIn(math.max(5, next_delay), GTasks.checkAndTriggerReminders)
    end
end

function GTasks.scheduleNextReminder()
    UIManager:unschedule(GTasks.checkAndTriggerReminders)
    UIManager:scheduleIn(2, GTasks.checkAndTriggerReminders)
end
function GTasks.buildHomeWidget(width, opts)
    local safe_width = width or 400
    local settings = getSettings()
    local tasks = settings:readSetting("tasks", {})

    local container = VerticalGroup:new{ align = "left" }
    local title_face = Font:getFace("smallinfofontbold", 18)
    local item_face = Font:getFace("smallinfofont", 15)

    local title_w = TextWidget:new{
        text = "MY TASKS",
        face = title_face,
        fgcolor = Blitbuffer.COLOR_BLACK,
    }
    local add_btn_text = TextWidget:new{
        text = " [ + Add ] ",
        face = title_face,
        fgcolor = Blitbuffer.COLOR_BLACK,
    }
    local spacer_w = math.max(10, safe_width - title_w:getSize().w - add_btn_text:getSize().w - Size.padding.large * 2)
    local spacer = HorizontalSpan:new{ width = spacer_w }

    local header_row = HorizontalGroup:new{
        align = "center",
        title_w,
        spacer,
        add_btn_text,
    }

    local header_tap = InputContainer:new{
        dimen = Geom:new{ w = safe_width, h = title_w:getSize().h + 8 },
        header_row,
    }
    header_tap.ges_events = {
        TapAdd = {
            GestureRange:new{ ges = "tap", range = function() return header_tap.dimen end },
        },
    }
    header_tap.onTapAdd = function()
        GTasks.startCreateFlow(function()
            UIManager:broadcastEvent(Event:new("SimpleUIRefresh"))
            UIManager:setDirty("all", "ui")
        end)
        return true
    end

    table.insert(container, header_tap)

    table.sort(tasks, function(a, b)
        if a.completed ~= b.completed then return not a.completed end
        return (a.due_date or "9999-99-99") < (b.due_date or "9999-99-99")
    end)

    local shown = 0
    for _, task in ipairs(tasks) do
        if not task.completed and shown < 4 then
            shown = shown + 1
            local bell = (task.remind_at and not task.reminded) and " 🔔" or ""
            local line = string.format("☐ %s  (%s)%s #%s",
                task.title,
                task.due_date or "No due date",
                bell,
                task.tag or "General"
            )

            local row_text = TextWidget:new{
                text = line,
                face = item_face,
                max_width = safe_width - Size.padding.large * 2,
            }
            local tappable_row = InputContainer:new{
                dimen = Geom:new{ w = safe_width, h = row_text:getSize().h + 10 },
                row_text,
            }
            tappable_row.ges_events = {
                TapTask = {
                    GestureRange:new{ ges = "tap", range = function() return tappable_row.dimen end },
                },
            }
            tappable_row.onTapTask = function()
                task.completed = true
                GTasks.saveAll(tasks)
                return true
            end

            table.insert(container, tappable_row)
        end
    end

    if shown == 0 then
        table.insert(container, TextWidget:new{
            text = "All caught up! Tap [+ Add] to create a task.",
            face = item_face,
            fgcolor = Blitbuffer.COLOR_DARK_GRAY,
        })
    end

    return FrameContainer:new{
        width = safe_width,
        padding = Size.padding.default,
        bordersize = (opts and opts.show_frame) and Size.border.thin or 0,
        background = (opts and opts.solid_bg) and Blitbuffer.COLOR_WHITE or nil,
        container,
    }
end

function GTasks:registerSimpleUIModule()
    local mod_def = {
        id = "gtasks",
        name = _("Pending Tasks"),
        description = _("Task list with + button and due dates"),
        default_enabled = true,
        build = GTasks.buildHomeWidget,
    }
    _G.SimpleUI_ExternalModules = _G.SimpleUI_ExternalModules or {}
    _G.SimpleUI_ExternalModules["gtasks"] = mod_def
end

function GTasks:init()
    self.filter_tag = nil
    self.ui.menu:registerToMainMenu(self)
    self:registerSimpleUIModule()
    GTasks.scheduleNextReminder()
end

function GTasks:onResume()
    GTasks.scheduleNextReminder()
end

function GTasks:addToMainMenu(menu_items)
    menu_items.gtasks = {
        text = _("My Tasks"),
        sorting_hint = "more_tools",
        callback = function() self:openTaskManager() end,
    }
end

function GTasks:openTaskManager()
    local settings = getSettings()
    local tasks = settings:readSetting("tasks", {})

    local items = {
        {
            text = _("+ New task"),
            callback = function()
                GTasks.startCreateFlow(function() self:openTaskManager() end)
            end,
        },
        {
            text = _("Filter by tag: ") .. (self.filter_tag or _("All")),
            callback = function() self:showTagFilter() end,
        },
    }

    table.sort(tasks, function(a, b)
        if a.completed ~= b.completed then return not a.completed end
        return (a.due_date or "9999-99-99") < (b.due_date or "9999-99-99")
    end)

    for _, task in ipairs(tasks) do
        if not self.filter_tag or task.tag == self.filter_tag then
            local check = task.completed and "☑ " or "☐ "
            local due = task.due_date and (" [" .. task.due_date .. "]") or ""
            local bell = (task.remind_at and not task.reminded) and " 🔔" or ""
            local tag_str = " #" .. (task.tag or "General")

            table.insert(items, {
                text = check .. task.title .. due .. bell .. tag_str,
                callback = function()
                    task.completed = not task.completed
                    GTasks.saveAll(tasks)
                    self:openTaskManager()
                end,
                hold_callback = function()
                    for i, t in ipairs(tasks) do
                        if t.id == task.id then table.remove(tasks, i) break end
                    end
                    GTasks.saveAll(tasks)
                    self:openTaskManager()
                end,
            })
        end
    end

    if self.menu_widget then UIManager:close(self.menu_widget) end
    self.menu_widget = Menu:new{
        title = _("Task List"),
        item_table = items,
        is_borderless = true,
        is_popout = false,
    }
    UIManager:show(self.menu_widget)
end

function GTasks:showTagFilter()
    local saved_tags = GTasks.getSavedTags()
    local buttons = {
        {{
            text = _("All"),
            callback = function()
                self.filter_tag = nil
                UIManager:close(self.tag_dialog)
                self:openTaskManager()
            end,
        }},
    }
    for _, tag_name in ipairs(saved_tags) do
        table.insert(buttons, {{
            text = "#" .. tag_name,
            callback = function()
                self.filter_tag = tag_name
                UIManager:close(self.tag_dialog)
                self:openTaskManager()
            end,
        }})
    end
    self.tag_dialog = ButtonDialog:new{ title = _("Filter by tag"), buttons = buttons }
    UIManager:show(self.tag_dialog)
end

return GTasks
