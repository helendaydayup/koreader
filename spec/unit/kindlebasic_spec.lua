describe("Kindle Basic slim reader", function()
    local Device, Screen, FileManager, UIManager, DocSettings, ReaderUI, Resume, Event, Geom
    local dir, book
    setup(function()
        require("commonrequire")
        Device = require("device")
        Device.model = "KindleBasic"
        Screen = Device.screen
        disable_plugins()
        FileManager = require("apps/filemanager/filemanager")
        UIManager = require("ui/uimanager")
        DocSettings = require("docsettings")
        ReaderUI = require("apps/reader/readerui")
        Resume = require("device/kindle/resume")
        Event = require("ui/event")
        Geom = require("ui/geometry")
        dir = require("datastorage"):getDataDir() .. "/documents"
        require("util").makePath(dir)
        book = dir .. "/sample.epub"
        require("ffi/util").copyFile("spec/front/unit/data/juliet.epub", book)
    end)

    after_each(function()
        if ReaderUI.instance then ReaderUI.instance:onClose() end
        if FileManager.instance then FileManager.instance:onClose() end
        UIManager:quit()
        Resume.complete()
        DocSettings:open(book):purge()
        require("ui/widget/booklist").resetBookInfoCache(book)
        G_reader_settings:delSetting("copt_font_size")
    end)

    it("falls back on a missing book or interrupted open until a successful render", function()
        assert.is_false(Resume.prepare(dir .. "/missing.epub"))
        assert.is_true(Resume.prepare(book))
        assert.is_false(Resume.prepare(book))
        ReaderUI:doShowReader(book)
        fastforward_ui_events()
        fastforward_ui_events()
        assert.is_true(Resume.prepare(book))
    end)

    it("uses the larger type for new books and preserves user and per-book choices", function()
        local config = require("configurable"):new{}
        local options = require("ui/data/creoptions")
        config:loadDefaults(options)
        assert.are.same(24, config.font_size)
        assert.are.same(115, config.line_spacing)
        assert.are.same({15, 15}, config.h_page_margins)
        assert.are.same(0.5, config.font_base_weight)
        G_reader_settings:saveSetting("copt_font_size", 28)
        config:loadDefaults(options)
        assert.are.same(28, config.font_size)
        local saved = DocSettings:open(book)
        saved:saveSetting("copt_font_size", 20)
        saved:saveSetting("copt_line_spacing", 100)
        saved:saveSetting("copt_font_base_weight", 0)
        config:loadSettings(saved, "copt_")
        assert.are.same(20, config.font_size)
        assert.are.same(100, config.line_spacing)
        assert.are.same(0, config.font_base_weight)
    end)

    it("shows recent titles, authors and progress without changing the file being opened", function()
        local settings = DocSettings:open(book)
        settings:saveSetting("doc_props", {title="Romeo and Juliet", authors="Shakespeare"})
        settings:saveSetting("percent_finished", 0.42)
        settings:flush()
        require("readhistory"):addItem(book)
        FileManager:showFiles(dir)
        local fm = FileManager.instance
        UIManager:forceRePaint()
        local chooser = fm.file_chooser
        local entry = chooser:getListItem(dir, "sample.epub", book, {mode="file", size=2000}, chooser.collates.strcoll)
        assert.are.same("42%", entry.mandatory_func())
        local by_size = chooser:getListItem(dir, "sample.epub", book, {mode="file", size=2000}, chooser.collates.size)
        assert.are.same(require("util").getFriendlySize(2000), by_size.mandatory)
        local row = fm.shelf_buttons.buttons_layout[1]
        local function tap(button)
            local pos = Geom:new{x=button.dimen.x + 10, y=button.dimen.y + 10}
            fm:handleEvent(Event:new("Gesture", {ges="tap", pos=pos}))
        end
        tap(row[2])
        local recent = fm.history.booklist_menu
        local item = recent.item_table[1]
        assert.are.same(book, item.file)
        assert.are.same("sample.epub", item.text)
        assert.are.same("Romeo and Juliet  ·  Shakespeare", item.text_func())
        assert.are.same("42%", item.mandatory_func())
        recent.close_callback()
        fm:onToggleSelectMode()
        UIManager:forceRePaint()
        assert.is_false(row[1].enabled)
        fm:onToggleSelectMode()
        UIManager:forceRePaint()
        local opened
        fm.openFile = function(_, file) opened = file end
        tap(row[1])
        assert.are.same(book, opened)
    end)

    it("applies the three refresh presets and respects a saved night interval", function()
        FileManager:showFiles(dir)
        local menu = dofile("frontend/ui/elements/refresh_menu_table.lua").sub_item_table
        for i, interval in ipairs({4, 8, 12}) do
            menu[i+3].callback()
            assert.are.same({interval, interval}, {UIManager:getRefreshRate()})
        end
        G_reader_settings:saveSetting("night_refresh_rate_2", 3)
        menu[5].callback()
        assert.are.same({8, 3}, {UIManager:getRefreshRate()})
    end)
end)
