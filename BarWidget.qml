import QtQuick
import QtQuick.Controls as QQC
import Quickshell
import Quickshell.Io
import qs.Commons
import qs.Commons as Commons
import qs.Ui
import "NewsModel.js" as NewsModel

BarWidget {
  id: root
  moduleName: "codefriendly.kagi-news"

  readonly property string categoriesUrl: "https://news.kagi.com/api/batches/latest/categories?lang=en"
  readonly property var defaultCategories: ["world", "tech", "business", "science"]
  readonly property color foreground: bar ? bar.foreground : Commons.Color.foreground
  readonly property color dim: Qt.darker(foreground, 1.55)
  readonly property color surface: Commons.Color.popups.background
  readonly property string fontFamily: bar ? bar.fontFamily : Style.font.family

  implicitWidth: button.implicitWidth
  implicitHeight: button.implicitHeight

  property var categories: []
  property var enabledSlugs: []
  property var enabledCategories: []
  property var availableCategories: []
  property var stories: []
  // Kept outside stories: replacing the list model resets its selection.
  property int expandedStoryIndex: -1
  property var readIds: []
  property var storyCache: ({})
  property var cacheOrder: []
  property string latestBatchId: ""
  property string latestBatchCreatedAt: ""
  readonly property int maxCachedCategories: 12
  readonly property bool activeStoriesUpdating: (storiesProc.running && storiesProc.categorySlug === activeSlug) || pendingStorySlug === activeSlug
  property bool opened: false
  property bool popoutSwitchClosing: false
  property string activeSlug: ""
  property string activeCategoryName: ""
  property string activeCategoryUuid: ""
  property string categoryQuery: ""
  property bool settingsOpen: false
  property bool categoriesLoading: false
  property bool storiesLoading: false
  property string errorText: ""
  property int selectedStoryIndex: 0
  property string pendingStorySlug: ""
  property string draggedCategorySlug: ""
  property int draggedCategoryTarget: -1

  function rebuildDerived() {
    var previousSlug = activeSlug
    enabledCategories = NewsModel.enabledCategoryRecords(categories, enabledSlugs)
    availableCategories = NewsModel.filteredAvailableCategories(categories, categoryQuery, enabledSlugs)
    if (enabledCategories.length > 0 && !enabledCategoryForSlug(activeSlug)) {
      activeSlug = enabledCategories[0].slug
      activeCategoryName = enabledCategories[0].name
      activeCategoryUuid = enabledCategories[0].id
    }
    if (previousSlug && activeSlug !== previousSlug) stories = []
  }

  function categoryForSlug(slug) {
    for (var i = 0; i < categories.length; i++) if (categories[i].slug === slug) return categories[i]
    return null
  }

  function enabledCategoryForSlug(slug) {
    for (var i = 0; i < enabledCategories.length; i++) if (enabledCategories[i].slug === slug) return enabledCategories[i]
    return null
  }

  function syncEnabledFromSettings() {
    var previousSlug = activeSlug
    enabledSlugs = NewsModel.normalizeEnabled(setting("enabledCategories", defaultCategories), defaultCategories)
    rebuildDerived()
    if (opened && previousSlug && activeSlug !== previousSlug) selectCategory(enabledCategoryForSlug(activeSlug), false)
  }

  function persistEnabled(next) {
    var normalized = NewsModel.normalizeEnabled(next, defaultCategories)
    var entry = { id: root.moduleName }
    for (var key in root.settings) if (key !== "id") entry[key] = root.settings[key]
    entry.enabledCategories = normalized.slice(0)
    errorText = ""
    root.settings = entry
    syncEnabledFromSettings()
    if (root.bar && root.bar.shell && typeof root.bar.shell.updateEntryInline === "function")
      root.bar.shell.updateEntryInline(root.moduleName, entry)
  }

  function toggleCategory(slug) {
    var next = enabledSlugs.slice(0)
    var index = next.indexOf(slug)
    if (index >= 0) {
      if (next.length === 1) return
      next.splice(index, 1)
    } else {
      if (next.length >= 24) {
        errorText = "Choose up to 24 categories."
        return
      }
      next.push(slug)
    }
    persistEnabled(next)
  }

  function moveCategory(slug, delta) {
    var from = enabledSlugs.indexOf(slug)
    moveCategoryToIndex(slug, from + (delta > 0 ? delta + 1 : delta))
  }

  function moveCategoryToIndex(slug, insertionIndex) {
    var next = enabledSlugs.slice(0)
    var from = next.indexOf(slug)
    if (from < 0) return
    var to = Math.max(0, Math.min(next.length, insertionIndex))
    next.splice(from, 1)
    if (to > from) to -= 1
    if (to === from) return
    next.splice(to, 0, slug)
    persistEnabled(next)
  }

  function enabledInsertionIndexAt(x, y) {
    var count = enabledCategoryRepeater.count
    if (count <= 0) return 0
    var closestRowY = 0
    var closestDistance = Number.MAX_VALUE
    for (var i = 0; i < count; i++) {
      var candidate = enabledCategoryRepeater.itemAt(i)
      if (!candidate) continue
      var centerY = candidate.y + candidate.height / 2
      var distance = Math.abs(y - centerY)
      if (distance < closestDistance) {
        closestDistance = distance
        closestRowY = centerY
      }
    }
    var insertionIndex = 0
    for (var j = 0; j < count; j++) {
      var item = enabledCategoryRepeater.itemAt(j)
      if (!item || Math.abs(item.y + item.height / 2 - closestRowY) > item.height / 2) continue
      if (x < item.x + item.width / 2) return j
      insertionIndex = j + 1
    }
    return insertionIndex
  }

  function cachedStories(slug) {
    var entry = storyCache[slug]
    return entry && Array.isArray(entry.stories) ? entry.stories : null
  }

  function cacheIsCurrent(slug) {
    var category = categoryForSlug(slug)
    return !!category && NewsModel.cacheEntryIsCurrent(storyCache[slug], latestBatchId, category.id)
  }

  function touchCache(slug) {
    cacheOrder = NewsModel.nextCacheOrder(cacheOrder, slug, maxCachedCategories).order
  }

  function storeStories(slug, batchId, categoryId, nextStories) {
    var nextCache = ({})
    for (var key in storyCache) nextCache[key] = storyCache[key]
    nextCache[slug] = { stories: nextStories, batchId: batchId, categoryId: categoryId, fetchedAt: Date.now() }
    var orderUpdate = NewsModel.nextCacheOrder(cacheOrder, slug, maxCachedCategories)
    for (var i = 0; i < orderUpdate.evicted.length; i++) delete nextCache[orderUpdate.evicted[i]]
    storyCache = nextCache
    cacheOrder = orderUpdate.order
  }

  function refreshCategories(forceStories) {
    if (categoriesProc.running) {
      if (forceStories) categoriesProc.forceStories = true
      return
    }
    categoriesLoading = true
    errorText = ""
    categoriesProc.oversized = false
    categoriesProc.forceStories = !!forceStories
    categoriesProc.responseHandled = false
    categoriesProc.command = ["curl", "-q", "-fsS", "--proto", "=https", "--proto-redir", "=https", "--tlsv1.2", "--connect-timeout", "4", "--max-time", "10", "--limit-rate", "64k", "--max-filesize", "262144", categoriesUrl]
    categoriesProc.running = true
  }

  function selectCategory(category, forceRefresh) {
    if (!category) return
    activeSlug = category.slug
    activeCategoryName = category.name
    activeCategoryUuid = category.id
    selectedStoryIndex = 0
    pendingStorySlug = ""
    errorText = ""

    var cached = cachedStories(category.slug)
    stories = cached || []
    if (cached) touchCache(category.slug)

    if (forceRefresh || !cached || !cacheIsCurrent(category.slug)) {
      if (categoriesLoading && !forceRefresh) return
      requestStories(!!forceRefresh)
    } else {
      pendingStorySlug = ""
    }
  }

  function requestStories(forceRefresh) {
    var category = categoryForSlug(activeSlug)
    if (!category) return
    activeCategoryName = category.name
    activeCategoryUuid = category.id
    if (!forceRefresh && cachedStories(category.slug) && cacheIsCurrent(category.slug)) return
    if (storiesProc.running && storiesProc.categorySlug === category.slug) {
      if (NewsModel.shouldQueueSameSlugRequest(forceRefresh, storiesProc.batchId, latestBatchId, storiesProc.categoryUuid, category.id)) {
        pendingStorySlug = category.slug
      }
      return
    }
    pendingStorySlug = category.slug
    if (!storiesProc.running) startPendingStoryRequest()
  }

  function startPendingStoryRequest() {
    if (storiesProc.running || !pendingStorySlug) return
    var category = categoryForSlug(pendingStorySlug)
    if (!category || !NewsModel.UUID_RE.test(category.id)) {
      pendingStorySlug = ""
      return
    }
    pendingStorySlug = ""
    storiesLoading = true
    errorText = ""
    storiesProc.oversized = false
    storiesProc.categorySlug = category.slug
    storiesProc.categoryUuid = category.id
    storiesProc.batchId = latestBatchId
    storiesProc.command = ["curl", "-q", "-fsS", "--proto", "=https", "--proto-redir", "=https", "--tlsv1.2", "--connect-timeout", "4", "--max-time", "12", "--limit-rate", "128k", "--max-filesize", "1048576",
      "https://news.kagi.com/api/batches/latest/categories/" + category.id + "/stories?limit=12&lang=en"]
    storiesProc.running = true
  }

  function refresh() {
    refreshCategories(true)
  }

  function setSettingsOpen(value) {
    settingsOpen = value
    categoryQuery = ""
    categorySearch.text = ""
    if (value) Qt.callLater(function() { categorySearch.forceActiveFocus() })
    else Qt.callLater(function() { keyCatcher.forceActiveFocus() })
  }

  function open() {
    opened = true
    popoutSwitchClosing = false
    expandedStoryIndex = -1
    setSettingsOpen(false)
    var cached = cachedStories(activeSlug)
    if (cached) stories = cached
    refreshCategories(false)
  }

  function close() {
    opened = false
    popoutSwitchClosing = false
  }

  function closeForPopoutSwitch() {
    popoutSwitchClosing = true
    opened = false
  }

  function toggle() { if (opened) close(); else open() }

  function switchPanel(direction) {
    if (bar && typeof bar.switchPanelFrom === "function") return bar.switchPanelFrom(root, direction)
    return false
  }

  function toggleStory(index) {
    if (index < 0 || index >= stories.length) return
    expandedStoryIndex = expandedStoryIndex === index ? -1 : index
    if (expandedStoryIndex === index) setRead(stories[index].id, true)
  }

  function setRead(id, read) {
    if ((readIds.indexOf(id) >= 0) === read) return
    readIds = NewsModel.updateReadIds(readIds, id, read)
    readFile.setText(JSON.stringify(readIds) + "\n")
    // Each monitor's bar has its own copy of this widget.
    var peers = bar && typeof bar.moduleWidgets === "function" ? bar.moduleWidgets(moduleName) : []
    for (var i = 0; i < peers.length; i++) if (peers[i]) peers[i].readIds = readIds
  }

  function openArticle(url) {
    if (NewsModel.isHttpsUrl(url)) Qt.openUrlExternally(url)
  }

  function openCitation(story, reference) {
    var match = String(reference || "").match(/^source:([1-9][0-9]?)$/)
    if (!match || !story || !Array.isArray(story.articles)) return
    var sourceNumber = Number(match[1])
    for (var i = 0; i < story.articles.length; i++) {
      if (story.articles[i].sourceNumber === sourceNumber) {
        openArticle(story.articles[i].link)
        return
      }
    }
  }

  onStoriesChanged: expandedStoryIndex = -1
  onSettingsChanged: syncEnabledFromSettings()
  Component.onCompleted: syncEnabledFromSettings()

  // Write only: FileView has no size limit, so readProc does the reading.
  FileView {
    id: readFile
    preload: false
    path: (Quickshell.env("XDG_STATE_HOME") || Quickshell.env("HOME") + "/.local/state") + "/omarchy/kagi-news/read.json"
    atomicWrites: true
    printErrors: false
  }

  // One byte over the limit, so parseReadIds can tell the file is too large.
  Process {
    id: readProc
    running: true
    command: ["timeout", "2", "head", "-c", String(NewsModel.MAX_READ_BYTES + 1), "--", readFile.path]
    stdout: StdioCollector {
      onStreamFinished: root.readIds = NewsModel.parseReadIds(text)
    }
  }

  Process {
    id: categoriesProc
    property bool oversized: false
    property bool forceStories: false
    property bool responseHandled: false
    stdout: StdioCollector {
      waitForEnd: false
      onDataChanged: if (String(text || "").length > 262144) {
        categoriesProc.oversized = true
        categoriesProc.running = false
      }
      onStreamFinished: {
        categoriesProc.responseHandled = true
        root.categoriesLoading = false
        try {
          if (categoriesProc.oversized) throw new Error("Response too large")
          var response = NewsModel.parseCategoryResponse(String(text || ""))
          root.latestBatchId = response.batchId
          root.latestBatchCreatedAt = response.createdAt
          root.categories = response.categories
          root.rebuildDerived()
          var initial = root.categoryForSlug(root.activeSlug) || (root.enabledCategories.length > 0 ? root.enabledCategories[0] : null)
          var forceStories = categoriesProc.forceStories
          categoriesProc.forceStories = false
          if (initial) root.selectCategory(initial, forceStories)
        } catch (e) {
          categoriesProc.forceStories = false
          root.errorText = root.categories.length > 0 ? "Could not refresh categories. Showing the last result." : "Kagi News categories are unavailable. Press R to retry."
        }
      }
    }
    onExited: function(exitCode, exitStatus) {
      if ((exitCode !== 0 || exitStatus !== 0) && !categoriesProc.responseHandled) {
        categoriesProc.forceStories = false
        root.categoriesLoading = false
        root.errorText = root.categories.length > 0 ? "Could not refresh categories. Showing the last result." : "Kagi News categories are unavailable. Press R to retry."
      }
    }
  }

  Process {
    id: storiesProc
    property string categorySlug: ""
    property string categoryUuid: ""
    property string batchId: ""
    property bool oversized: false
    stdout: StdioCollector {
      waitForEnd: false
      onDataChanged: if (String(text || "").length > 1048576) {
        storiesProc.oversized = true
        storiesProc.running = false
      }
      onStreamFinished: {
        try {
          if (storiesProc.oversized) throw new Error("Response too large")
          var response = NewsModel.parseStoryResponse(String(text || ""))
          if (response.batchId && storiesProc.batchId && response.batchId !== storiesProc.batchId)
            throw new Error("Story batch changed during refresh")
          root.storeStories(storiesProc.categorySlug, response.batchId, storiesProc.categoryUuid, response.stories)
          if (storiesProc.categorySlug === root.activeSlug && storiesProc.categoryUuid === root.activeCategoryUuid) {
            root.stories = response.stories
            root.errorText = ""
          }
        } catch (e) {
          if (storiesProc.categorySlug === root.activeSlug)
            root.errorText = root.stories.length > 0 ? "Could not update stories. Showing the cached briefing." : "Stories are unavailable. Press R to retry."
        }
      }
    }
    onExited: function(exitCode, exitStatus) {
      root.storiesLoading = false
      if ((exitCode !== 0 || exitStatus !== 0) && storiesProc.categorySlug === root.activeSlug)
        root.errorText = root.stories.length > 0 ? "Could not update stories. Showing the cached briefing." : "Stories are unavailable. Press R to retry."
      if (root.pendingStorySlug) Qt.callLater(function() { root.startPendingStoryRequest() })
    }
  }

  IpcHandler {
    target: "codefriendly.kagi-news"
    function open(): void { root.open() }
    function close(): void { root.close() }
    function show(): void { root.open() }
    function hide(): void { root.close() }
    function toggle(): void { root.toggle() }
    function refresh(): string { root.broadcast("refresh"); return "ok" }
  }

  BarIconButton {
    id: button
    anchors.fill: parent
    bar: root.bar
    text: "󰎕"
    active: root.errorText !== ""
    tooltipText: "Kagi News"
    onPressed: function(buttonCode) {
      if (buttonCode === Qt.MiddleButton) root.refresh()
      else root.toggle()
    }
  }

  KeyboardPanel {
    id: panel
    anchorItem: button
    owner: root
    bar: root.bar
    open: root.opened
    centerOnBar: true
    focusTarget: keyCatcher
    contentWidth: panel.fittedContentWidth(Style.space(760))
    contentHeight: panel.cappedContentHeight(Style.space(720))

    PanelKeyCatcher {
      id: keyCatcher
      anchors.fill: parent
      blocked: categorySearch.activeFocus
      onMoveRequested: function(dx, dy) {
        if (root.settingsOpen) return
        if (dx !== 0 && root.enabledCategories.length > 0) {
          var current = 0
          for (var i = 0; i < root.enabledCategories.length; i++) if (root.enabledCategories[i].slug === root.activeSlug) current = i
          var next = (current + dx + root.enabledCategories.length) % root.enabledCategories.length
          root.selectCategory(root.enabledCategories[next])
        }
        if (dy !== 0 && root.stories.length > 0)
          root.selectedStoryIndex = Math.max(0, Math.min(root.stories.length - 1, root.selectedStoryIndex + dy))
      }
      onActivateRequested: if (!root.settingsOpen) root.toggleStory(root.selectedStoryIndex)
      onCloseRequested: {
        if (root.settingsOpen) root.setSettingsOpen(false)
        else root.close()
      }
      onTabRequested: function(direction) { root.switchPanel(direction) }
      onTextKey: function(text) {
        if (text === "r" || text === "R") root.refresh()
        else if (text === "s" || text === "S") root.setSettingsOpen(!root.settingsOpen)
      }

      Item {
        anchors.fill: parent

        Item {
          id: header
          anchors.left: parent.left
          anchors.right: parent.right
          anchors.top: parent.top
          height: Style.space(44)

          Text {
            textFormat: Text.PlainText
            anchors.left: parent.left
            anchors.verticalCenter: parent.verticalCenter
            text: root.settingsOpen ? "Choose categories" : "Kagi News"
            color: root.foreground
            font.family: root.fontFamily
            font.pixelSize: Style.font.title
            font.bold: true
          }

          Row {
            anchors.right: parent.right
            anchors.verticalCenter: parent.verticalCenter
            spacing: Style.spacing.xs

            Button {
              text: root.activeStoriesUpdating ? "Updating…" : (root.categoriesLoading ? "Checking…" : "Refresh")
              iconText: root.activeStoriesUpdating || root.categoriesLoading ? "󰦖" : "󰑐"
              iconSpinning: root.activeStoriesUpdating || root.categoriesLoading
              foreground: root.foreground
              fontFamily: root.fontFamily
              fontSize: Style.font.bodySmall
              enabled: !root.activeStoriesUpdating && !root.categoriesLoading
              onClicked: root.refresh()
            }

            Button {
              text: root.settingsOpen ? "Done" : "Categories"
              iconText: root.settingsOpen ? "✓" : "󰒓"
              selected: root.settingsOpen
              foreground: root.foreground
              fontFamily: root.fontFamily
              fontSize: Style.font.bodySmall
              onClicked: root.setSettingsOpen(!root.settingsOpen)
            }
          }
        }

        Item {
          id: tabStrip
          visible: !root.settingsOpen
          anchors.left: parent.left
          anchors.right: parent.right
          anchors.top: header.bottom
          height: Style.space(42)

          ListView {
            anchors.fill: parent
            orientation: ListView.Horizontal
            spacing: Style.spacing.xs
            clip: true
            boundsBehavior: Flickable.StopAtBounds
            model: root.enabledCategories

            delegate: Button {
              required property var modelData
              text: modelData.name
              selected: modelData.slug === root.activeSlug
              foreground: root.foreground
              fontFamily: root.fontFamily
              fontSize: Style.font.bodySmall
              verticalPadding: Style.spacing.controlPaddingY
              onClicked: root.selectCategory(modelData)
            }
          }
        }

        Rectangle {
          id: separator
          anchors.left: parent.left
          anchors.right: parent.right
          anchors.top: root.settingsOpen ? header.bottom : tabStrip.bottom
          height: Style.spacing.hairline
          color: root.foreground
          opacity: 0.16
        }

        Text {
          id: statusLine
          visible: root.errorText !== ""
          anchors.left: parent.left
          anchors.right: parent.right
          anchors.top: separator.bottom
          topPadding: Style.spacing.sm
          bottomPadding: Style.spacing.sm
          textFormat: Text.PlainText
          text: root.errorText
          color: Commons.Color.urgent
          font.family: root.fontFamily
          font.pixelSize: Style.font.caption
          wrapMode: Text.WordWrap
        }

        Item {
          id: mainContent
          visible: !root.settingsOpen
          anchors.left: parent.left
          anchors.right: parent.right
          anchors.top: statusLine.visible ? statusLine.bottom : separator.bottom
          anchors.bottom: footer.top
          anchors.topMargin: Style.spacing.sm
          anchors.bottomMargin: Style.spacing.sm

          Text {
            visible: root.stories.length === 0 && (root.categoriesLoading || root.activeStoriesUpdating)
            anchors.centerIn: parent
            text: "Fetching today's briefing…"
            textFormat: Text.PlainText
            color: root.dim
            font.family: root.fontFamily
            font.pixelSize: Style.font.body
          }

          Text {
            visible: !root.categoriesLoading && !root.activeStoriesUpdating && root.stories.length === 0 && root.errorText === ""
            anchors.centerIn: parent
            text: "No stories in this category."
            textFormat: Text.PlainText
            color: root.dim
            font.family: root.fontFamily
            font.pixelSize: Style.font.body
          }

          ListView {
            id: storyList
            anchors.fill: parent
            model: root.stories
            clip: true
            spacing: Style.spacing.xs
            boundsBehavior: Flickable.StopAtBounds
            currentIndex: root.selectedStoryIndex
            // An animated move lands in the wrong place when stories change height.
            highlightMoveDuration: 0
            onCurrentIndexChanged: root.selectedStoryIndex = currentIndex
            QQC.ScrollBar.vertical: QQC.ScrollBar { policy: QQC.ScrollBar.AsNeeded }

            delegate: BorderSurface {
              id: storyCard
              required property var modelData
              required property int index
              readonly property bool expanded: root.expandedStoryIndex === index
              readonly property bool read: root.readIds.indexOf(modelData.id) >= 0
              width: ListView.view.width - (storyList.contentHeight > storyList.height ? Style.space(10) : 0)
              height: storyBody.implicitHeight + Style.spacing.lg * 2
              radius: Style.cornerRadius
              color: index === root.selectedStoryIndex ? Style.hoverFillFor(root.foreground, Commons.Color.accent) : "transparent"
              borderSpec: index === root.selectedStoryIndex ? Border.controlSpec("hover-cursor", root.foreground, Commons.Color.accent) : Border.none()

              Column {
                id: storyBody
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.verticalCenter: parent.verticalCenter
                anchors.leftMargin: Style.spacing.lg
                anchors.rightMargin: Style.spacing.lg
                spacing: Style.spacing.sm

                Text {
                  width: parent.width - readToggle.width
                  textFormat: Text.PlainText
                  id: storyTitle
                  text: (storyCard.index === root.selectedStoryIndex ? "›  " : "") + (storyCard.modelData.emoji ? storyCard.modelData.emoji + "  " : "") + storyCard.modelData.title
                  color: root.foreground
                  font.family: root.fontFamily
                  font.pixelSize: Style.font.heading
                  font.weight: storyCard.read ? Font.Normal : Font.DemiBold
                  wrapMode: Text.WordWrap
                }

                Text {
                  visible: storyCard.modelData.category || storyCard.modelData.location
                  width: parent.width - readToggle.width
                  textFormat: Text.PlainText
                  text: [storyCard.modelData.category, storyCard.modelData.location].filter(function(v) { return !!v }).join(" · ")
                  color: root.dim
                  font.family: root.fontFamily
                  font.pixelSize: Style.font.caption
                  elide: Text.ElideRight
                }

                Column {
                  visible: storyCard.expanded && storyCard.modelData.sections.length > 0
                  width: parent.width
                  spacing: Style.spacing.lg

                  Repeater {
                    model: storyCard.modelData.sections

                    Column {
                      required property var modelData
                      width: parent.width
                      spacing: Style.spacing.xs

                      Text {
                        width: parent.width
                        textFormat: Text.PlainText
                        text: parent.modelData.label
                        color: root.foreground
                        opacity: 0.9
                        font.family: root.fontFamily
                        font.pixelSize: Style.font.bodySmall
                        font.weight: Font.DemiBold
                      }

                      Repeater {
                        model: parent.modelData.items

                        Row {
                          required property var modelData
                          width: parent.width
                          spacing: Style.spacing.sm

                          Text {
                            visible: parent.modelData.bullet
                            textFormat: Text.PlainText
                            text: "•"
                            color: root.dim
                            font.family: root.fontFamily
                            font.pixelSize: Style.font.bodySmall
                          }

                          Column {
                            id: itemContent
                            property var itemData: parent.modelData
                            width: parent.width - (itemData.bullet ? Style.space(14) : 0)
                            spacing: Style.spacing.xs

                            Text {
                              visible: itemContent.itemData.meta !== ""
                              width: parent.width
                              textFormat: Text.PlainText
                              text: itemContent.itemData.meta
                              color: root.dim
                              font.family: root.fontFamily
                              font.pixelSize: Style.font.caption
                              font.weight: Font.Medium
                            }

                            Column {
                              width: parent.width
                              spacing: Style.spacing.sm

                              Repeater {
                                model: itemContent.itemData.paragraphs

                                Text {
                                  required property string modelData
                                  width: parent.width
                                  textFormat: Text.StyledText
                                  text: modelData
                                  color: root.foreground
                                  linkColor: Commons.Color.accent
                                  opacity: itemContent.itemData.quote ? 0.9 : 0.8
                                  font.family: root.fontFamily
                                  font.pixelSize: Style.font.bodySmall
                                  font.italic: itemContent.itemData.quote
                                  wrapMode: Text.WordWrap
                                  lineHeightMode: Text.ProportionalHeight
                                  lineHeight: 1.24
                                  onLinkActivated: function(link) { root.openCitation(storyCard.modelData, link) }
                                }
                              }
                            }
                          }
                        }
                      }
                    }
                  }
                }

                Column {
                  visible: storyCard.expanded && storyCard.modelData.articles.length > 0
                  width: parent.width
                  spacing: Style.spacing.xs

                  Text {
                    width: parent.width
                    textFormat: Text.PlainText
                    text: "Sources"
                    color: root.foreground
                    opacity: 0.9
                    font.family: root.fontFamily
                    font.pixelSize: Style.font.bodySmall
                    font.weight: Font.DemiBold
                  }

                  Flow {
                    width: parent.width
                    spacing: Style.spacing.xs

                    Repeater {
                      model: storyCard.modelData.articles
                      Button {
                        required property var modelData
                        text: modelData.sourceNumber + " · " + modelData.domain
                        tooltipText: modelData.title
                        foreground: root.foreground
                        fontFamily: root.fontFamily
                        fontSize: Style.font.caption
                        bordered: true
                        onClicked: root.openArticle(modelData.link)
                      }
                    }
                  }
                }
              }

              MouseArea {
                x: storyBody.x
                y: storyBody.y
                width: storyBody.width
                height: Math.min(storyBody.height, storyTitle.height + Style.spacing.sm + (storyCard.modelData.category || storyCard.modelData.location ? Style.font.caption : 0))
                acceptedButtons: Qt.LeftButton
                cursorShape: Qt.PointingHandCursor
                onClicked: {
                  root.selectedStoryIndex = storyCard.index
                  root.toggleStory(storyCard.index)
                }
              }

              Text {
                id: readToggle
                anchors.right: storyBody.right
                y: storyBody.y
                width: Style.space(32)
                height: Math.min(storyBody.height, Style.space(32))
                horizontalAlignment: Text.AlignRight
                verticalAlignment: Text.AlignVCenter
                textFormat: Text.PlainText
                text: storyCard.read ? "󰗠" : "󰗡"
                color: storyCard.read || readToggleArea.containsMouse ? Commons.Color.accent : root.dim
                font.family: root.fontFamily
                font.pixelSize: Style.font.heading
                Accessible.role: Accessible.CheckBox
                Accessible.name: "Read"
                Accessible.checked: storyCard.read
                QQC.ToolTip.visible: readToggleArea.containsMouse
                QQC.ToolTip.text: storyCard.read ? "Mark as unread" : "Mark as read"

                MouseArea {
                  id: readToggleArea
                  anchors.fill: parent
                  hoverEnabled: true
                  cursorShape: Qt.PointingHandCursor
                  onClicked: root.setRead(storyCard.modelData.id, !storyCard.read)
                }
              }
            }
          }
        }

        Item {
          id: settingsContent
          visible: root.settingsOpen
          anchors.left: parent.left
          anchors.right: parent.right
          anchors.top: statusLine.visible ? statusLine.bottom : separator.bottom
          anchors.bottom: footer.top
          anchors.topMargin: Style.spacing.md
          anchors.bottomMargin: Style.spacing.sm

          Column {
            id: categorySettingsControls
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.top: parent.top
            spacing: Style.spacing.md

            Row {
              width: parent.width
              spacing: Style.spacing.lg

              Text {
                id: enabledHeading
                textFormat: Text.PlainText
                text: "Enabled"
                color: root.foreground
                font.family: root.fontFamily
                font.pixelSize: Style.font.bodySmall
                font.weight: Font.DemiBold
              }

              Text {
                anchors.baseline: enabledHeading.baseline
                textFormat: Text.PlainText
                text: "Use × to disable · Drag chips to reorder"
                color: root.dim
                font.family: root.fontFamily
                font.pixelSize: Style.font.caption
              }
            }

            Item {
              id: enabledCategoryArea
              width: parent.width
              height: enabledCategoryFlow.height

              Flow {
                id: enabledCategoryFlow
                width: parent.width
                spacing: Style.spacing.sm
                height: childrenRect.height

                Repeater {
                  id: enabledCategoryRepeater
                  model: root.enabledCategories

                BorderSurface {
                  id: enabledChip
                  required property var modelData
                  required property int index
                  width: Math.min(enabledCategoryFlow.width, enabledChipContent.implicitWidth + Style.space(20))
                  height: Style.space(36)
                  radius: Style.cornerRadius
                  color: Style.selectedFillFor(root.foreground, Commons.Color.accent)
                  borderSpec: Border.controlSpec(root.draggedCategoryTarget === index || root.draggedCategoryTarget === index + 1 ? "selected" : "normal", root.foreground, Commons.Color.accent)
                  opacity: root.draggedCategorySlug === modelData.slug ? 0.84 : 1
                  z: enabledChipDrag.active ? 10 : 0
                  transform: Translate {
                    x: enabledChipDrag.active ? enabledChipDrag.activeTranslation.x : 0
                    y: enabledChipDrag.active ? enabledChipDrag.activeTranslation.y : 0
                  }

                  Row {
                    id: enabledChipContent
                    anchors.centerIn: parent
                    anchors.horizontalCenterOffset: Style.space(4)

                    Text {
                      anchors.verticalCenter: parent.verticalCenter
                      textFormat: Text.PlainText
                      text: enabledChip.modelData.name
                      color: root.foreground
                      font.family: root.fontFamily
                      font.pixelSize: Style.font.bodySmall
                    }

                    Text {
                      anchors.verticalCenter: parent.verticalCenter
                      visible: enabledChip.modelData.storyCount > 0
                      textFormat: Text.PlainText
                      text: " · " + enabledChip.modelData.storyCount
                      color: root.dim
                      font.family: root.fontFamily
                      font.pixelSize: Style.font.caption
                    }

                    Item {
                      visible: root.enabledSlugs.length > 1
                      width: Style.space(32)
                      height: enabledChip.height

                      Rectangle {
                        anchors.right: parent.right
                        anchors.verticalCenter: parent.verticalCenter
                        width: Style.space(22)
                        height: width
                        radius: width / 2
                        color: removeHover.hovered ? Style.hoverFillFor(root.foreground, Commons.Color.accent) : "transparent"
                        Behavior on color { ColorAnimation { duration: 100 } }

                        Text {
                          anchors.centerIn: parent
                          textFormat: Text.PlainText
                          text: "×"
                          color: removeHover.hovered ? Commons.Color.accent : root.foreground
                          font.family: root.fontFamily
                          font.pixelSize: Style.font.title
                        }
                      }

                      HoverHandler { id: removeHover }
                      TapHandler { onTapped: root.toggleCategory(enabledChip.modelData.slug) }
                      QQC.ToolTip.visible: removeHover.hovered
                      QQC.ToolTip.text: "Disable category"
                    }
                  }

                  DragHandler {
                    id: enabledChipDrag
                    target: null
                    onActiveTranslationChanged: {
                      if (!active) return
                      var pointerX = enabledChip.x + enabledChip.width / 2 + activeTranslation.x
                      var pointerY = enabledChip.y + enabledChip.height / 2 + activeTranslation.y
                      root.draggedCategoryTarget = root.enabledInsertionIndexAt(pointerX, pointerY)
                    }
                    onActiveChanged: {
                      if (active) {
                        root.draggedCategorySlug = enabledChip.modelData.slug
                        root.draggedCategoryTarget = enabledChip.index
                      } else if (root.draggedCategorySlug === enabledChip.modelData.slug) {
                        var targetIndex = root.draggedCategoryTarget
                        root.draggedCategorySlug = ""
                        root.draggedCategoryTarget = -1
                        if (targetIndex >= 0) root.moveCategoryToIndex(enabledChip.modelData.slug, targetIndex)
                      }
                    }
                  }
                }
              }
            }

              Rectangle {
                readonly property int targetIndex: root.draggedCategoryTarget
                readonly property var targetItem: enabledCategoryRepeater.count > 0 && targetIndex >= 0
                  ? enabledCategoryRepeater.itemAt(Math.min(targetIndex, enabledCategoryRepeater.count - 1)) : null
                visible: root.draggedCategorySlug !== "" && targetItem !== null
                x: targetItem ? (targetIndex < enabledCategoryRepeater.count
                  ? targetItem.x - Style.spacing.xs / 2
                  : targetItem.x + targetItem.width + Style.spacing.xs / 2) : 0
                y: targetItem ? targetItem.y : 0
                width: Style.space(2)
                height: targetItem ? targetItem.height : 0
                radius: width / 2
                color: Commons.Color.accent
                z: 20
              }
            }

            TextField {
              id: categorySearch
              width: parent.width
              placeholderText: "Search available categories…"
              foreground: root.foreground
              font.family: root.fontFamily
              onTextChanged: {
                root.categoryQuery = text
                root.rebuildDerived()
              }
              Keys.onEscapePressed: {
                if (text) text = ""
                else root.setSettingsOpen(false)
              }
            }

            Text {
              textFormat: Text.PlainText
              text: "Available · " + root.availableCategories.length
              color: root.foreground
              font.family: root.fontFamily
              font.pixelSize: Style.font.bodySmall
              font.weight: Font.DemiBold
            }
          }

          Flickable {
            id: availableCategoryScroller
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.top: categorySettingsControls.bottom
            anchors.bottom: parent.bottom
            anchors.topMargin: Style.spacing.sm
            contentWidth: width
            contentHeight: root.availableCategories.length > 0 ? availableCategoryFlow.height : availableEmptyText.implicitHeight
            clip: true
            boundsBehavior: Flickable.StopAtBounds
            QQC.ScrollBar.vertical: QQC.ScrollBar {
              id: availableCategoryScrollbar
              policy: QQC.ScrollBar.AlwaysOn
              visible: availableCategoryScroller.contentHeight > availableCategoryScroller.height
            }

            Flow {
              id: availableCategoryFlow
              visible: root.availableCategories.length > 0
              width: availableCategoryScroller.width - Style.space(14)
              spacing: Style.spacing.sm
              height: childrenRect.height

              Repeater {
                model: root.availableCategories

                BorderSurface {
                  id: availableChip
                  required property var modelData
                  width: Math.min(availableCategoryFlow.width, availableChipContent.implicitWidth + Style.space(24))
                  height: Style.space(36)
                  radius: Style.cornerRadius
                  color: "transparent"
                  borderSpec: Border.controlSpec("normal", root.foreground, Commons.Color.accent)

                  Row {
                    id: availableChipContent
                    anchors.centerIn: parent

                    Text {
                      textFormat: Text.PlainText
                      text: availableChip.modelData.name
                      color: root.foreground
                      font.family: root.fontFamily
                      font.pixelSize: Style.font.bodySmall
                    }

                    Text {
                      visible: availableChip.modelData.storyCount > 0
                      textFormat: Text.PlainText
                      text: " · " + availableChip.modelData.storyCount
                      color: root.dim
                      font.family: root.fontFamily
                      font.pixelSize: Style.font.caption
                    }
                  }

                  TapHandler { onTapped: root.toggleCategory(availableChip.modelData.slug) }
                }
              }
            }

            Text {
              id: availableEmptyText
              visible: root.availableCategories.length === 0
              width: availableCategoryScroller.width
              textFormat: Text.PlainText
              text: root.categoryQuery ? "No available categories match your search." : "All categories are enabled."
              color: root.dim
              font.family: root.fontFamily
              font.pixelSize: Style.font.bodySmall
              wrapMode: Text.WordWrap
            }
          }
        }

        Item {
          id: footer
          anchors.left: parent.left
          anchors.right: parent.right
          anchors.bottom: parent.bottom
          height: Style.space(34)

          Text {
            anchors.left: parent.left
            anchors.verticalCenter: parent.verticalCenter
            textFormat: Text.PlainText
            text: root.settingsOpen ? root.enabledSlugs.length + " tabs enabled" : "←/→ categories  ·  ↑/↓ stories  ·  Enter expand"
            color: root.dim
            font.family: root.fontFamily
            font.pixelSize: Style.font.caption
          }

          Text {
            anchors.right: parent.right
            anchors.verticalCenter: parent.verticalCenter
            textFormat: Text.PlainText
            text: "Powered by Kagi News"
            color: root.dim
            font.family: root.fontFamily
            font.pixelSize: Style.font.caption

            MouseArea {
              anchors.fill: parent
              cursorShape: Qt.PointingHandCursor
              onClicked: root.openArticle("https://kite.kagi.com/")
            }
          }
        }
      }
    }
  }
}
