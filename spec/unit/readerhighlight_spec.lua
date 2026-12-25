describe("Reader highlights in the slim build", function()
    local DocumentRegistry, ReaderUI, Screen, UIManager, Geom, Event, Dispatcher
    local reader, highlight, pdf, epub

    setup(function()
        require("commonrequire")
        disable_plugins()
        DocumentRegistry = require("document/documentregistry")
        ReaderUI = require("apps/reader/readerui")
        Screen = require("device").screen
        UIManager = require("ui/uimanager")
        Geom = require("ui/geometry")
        Event = require("ui/event")
        Dispatcher = require("dispatcher")
        Dispatcher:init()
        local dir = require("datastorage"):getDataDir()
        pdf, epub = dir .. "/readerhighlight.pdf", dir .. "/readerhighlight.epub"
        local copy = require("ffi/util").copyFile
        copy("spec/front/unit/data/sample.pdf", pdf)
        copy("spec/front/unit/data/juliet.epub", epub)
    end)

    local function open(file)
        reader = ReaderUI:new{
            dimen = Screen:getSize(),
            document = DocumentRegistry:openDocument(file),
            _testsuite = true,
        }
        highlight = reader.highlight
        UIManager:show(reader)
    end

    after_each(function()
        highlight:onClose()
        reader:onClose()
        UIManager:quit()
        G_reader_settings:delSetting("default_highlight_action")
        for _, file in ipairs({pdf, epub}) do
            require("docsettings"):open(file):purge()
        end
    end)

    local function selectText(x, y, end_x, end_y)
        highlight:onHold(nil, {pos = Geom:new{x=x, y=y}})
        if end_x then
            highlight:onHoldPan(nil, {pos = Geom:new{x=end_x, y=end_y}})
        end
        highlight:onHoldRelease()
    end

    it("offers the selection menu and saves an EPUB word", function()
        open(epub)
        reader.rolling:onGotoPage(10)
        selectText(400, 70)
        assert.is_truthy(highlight.highlight_dialog)
        highlight:showHighlightPrompt()
        assert.are.same("thy", reader.annotation.annotations[1].text)
    end)

    for _, scroll in ipairs({false, true}) do
        local mode = scroll and "scroll" or "page"
        it("saves text but ignores image-only areas in PDF " .. mode .. " mode", function()
            open(pdf)
            reader:handleEvent(Event:new("SetScrollMode", scroll))
            reader.paging:onGotoPage(10)
            selectText(86, 158, 402, 145)
            assert.is_truthy(highlight.highlight_dialog)
            highlight:showHighlightPrompt()
            local saved = reader.annotation.annotations[1]
            assert.is_true(#saved.text > 0 and #saved.pboxes > 0)

            reader.paging:onGotoPage(28)
            assert.are.same(0, #reader.document:getPageTextBoxes(28))
            assert.are.same({0, 0}, {reader.view:getCurrentPageLineWordCounts()})
            selectText(450, 60)
            selectText(150, 100, 560, 80)
            assert.is_nil(highlight.selected_text)
            assert.is_nil(highlight.highlight_dialog)
            assert.are.same(1, #reader.annotation.annotations)
            highlight:onTranslateCurrentPage()
            assert.are.same("No text selected.", UIManager:getTopmostVisibleWidget().text)
        end)
    end

    it("draws saved OCR coordinates and preserves the note when extension fails", function()
        open(pdf)
        reader:handleEvent(Event:new("SetScrollMode", false))
        reader.paging:onGotoPage(28)
        local item = {
            page = 28, drawer = "lighten", text = "OCR", note = "my note",
            pos0 = {page=28, x=100, y=100}, pos1 = {page=28, x=130, y=120},
            pboxes = {{x=100, y=100, w=30, h=20}},
        }
        reader.annotation.annotations = {item}
        reader.view:drawSavedHighlight(Screen.bb, 0, 0)
        assert.are.same(1, #reader.view.highlight.visible_boxes)
        highlight:updateHighlight(1, 0, 1)
        reader.bookmark:setHighlightedText(1, nil, function() error("reset discarded OCR text") end)
        assert.are.same("OCR", item.text)
        UIManager:close(UIManager:getTopmostVisibleWidget())
        highlight:startSelection(1)
        reader.paging:onGotoPage(10)
        selectText(260, 70)
        assert.are.same(1, #reader.annotation.annotations)
        assert.are.same("my note", reader.annotation.annotations[1].note)
        assert.are.same(28, reader.annotation.annotations[1].page)
    end)

    it("keeps legacy action numbers and ignores unavailable crop modes", function()
        G_reader_settings:saveSetting("default_highlight_action", "dictionary")
        open(pdf)
        assert.are.same("ask", G_reader_settings:readSetting("default_highlight_action"))
        for _, id in ipairs({7, 8, 9}) do
            Dispatcher:execute({set_highlight_action=id})
            assert.are.same(id == 9 and "search" or "ask", G_reader_settings:readSetting("default_highlight_action"))
        end
        Dispatcher:execute({cycle_highlight_action=true})
        assert.are.same("ask", G_reader_settings:readSetting("default_highlight_action"))
        for _, mode in ipairs({"auto", "semi-auto"}) do
            Dispatcher:execute({kopt_trim_page=mode})
            assert.are.same(3, reader.document.configurable.trim_page)
            assert.is_nil(reader.cropping.bbox_widget)
        end
        Dispatcher:execute({kopt_trim_page="manual"})
        assert.are.same(0, reader.document.configurable.trim_page)
        assert.is_truthy(reader.cropping.bbox_widget)
        reader.cropping:onCancelPageCrop()
    end)
end)
