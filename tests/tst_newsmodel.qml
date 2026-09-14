import QtQuick
import QtTest
import "../NewsModel.js" as NewsModel

TestCase {
  name: "NewsModel"

  function test_parseCategories_rejects_invalid_and_deduplicates() {
    var raw = JSON.stringify({
      batchId: "49f0f05f-29ef-4305-95f4-80ff479ef154",
      createdAt: "2026-09-14T12:00:09.921Z",
      categories: [
      { id: "93f2ac1c-e631-4609-888b-39d21ad8b980", categoryId: "world", categoryName: "World", clusterCount: 99, sourceLanguage: "en", timestamp: 1789371778 },
      { id: "93f2ac1c-e631-4609-888b-39d21ad8b980", categoryId: "world", categoryName: "Duplicate", clusterCount: 2 },
      { id: "not-a-uuid", categoryId: "bad", categoryName: "Bad" },
      { id: "93f2ac1c-e631-4609-888b-39d21ad8b980", categoryId: "duplicate-id", categoryName: "Duplicate UUID" },
      { id: "67e5b545-b055-4202-92b8-c74152912619", categoryId: "__proto__", categoryName: "Reserved" },
      { id: "67e5b545-b055-4202-92b8-c74152912619", categoryId: "../science", categoryName: "Traversal" }
    ] })
    var response = NewsModel.parseCategoryResponse(raw)
    var parsed = NewsModel.parseCategories(raw)
    compare(response.batchId, "49f0f05f-29ef-4305-95f4-80ff479ef154")
    compare(response.createdAt, "2026-09-14T12:00:09.921Z")
    compare(parsed.length, 1)
    compare(parsed[0].name, "World")
    compare(parsed[0].storyCount, 12)
    compare(parsed[0].timestamp, 1789371778)
  }

  function test_filteredAvailableCategories_excludes_enabled() {
    var categories = [
      { id: "93f2ac1c-e631-4609-888b-39d21ad8b980", slug: "world", name: "World", storyCount: 12 },
      { id: "67e5b545-b055-4202-92b8-c74152912619", slug: "science", name: "Science", storyCount: 3 },
      { id: "ae0172d8-9d70-4cf2-9faa-e63895782a88", slug: "business", name: "Business", storyCount: 6 }
    ]
    var available = NewsModel.filteredAvailableCategories(categories, "", ["science", "world"])
    compare(available.length, 1)
    compare(available[0].slug, "business")
    compare(NewsModel.filteredAvailableCategories(categories, "sci", ["world"])[0].slug, "science")
  }

  function test_parseStories() {
    var input = []
    for (var i = 0; i < 20; i++) input.push({
      id: "story-" + i,
      title: "Title\u0000 " + i,
      short_summary: " Summary <b>text</b> [example.com#1]\n\nSecond paragraph ",
      talking_points: ["One [example.com#1]", "Two [missing.example#1][also.missing#1].", "Later [second.example#1]"],
      perspectives: [{ text: "Perspective [example.com#1]", sources: [] }],
      timeline: [{ date: "Today", content: "Event [example.com#1]" }],
      scientific_significance: ["Significance"],
      quote: "Quoted words",
      quote_author: "Reporter",
      quote_attribution: "Interview",
      articles: [
        { title: "Second", domain: "second.example", link: "https://second.example/story" },
        { title: "Good", domain: "example.com", link: "https://example.com/story" },
        { title: "Bad", domain: "bad.example", link: "javascript:alert(1)" }
      ]
    })
    var raw = JSON.stringify({ batchId: "49f0f05f-29ef-4305-95f4-80ff479ef154", stories: input })
    var response = NewsModel.parseStoryResponse(raw)
    var parsed = NewsModel.parseStories(raw)
    compare(response.batchId, "49f0f05f-29ef-4305-95f4-80ff479ef154")
    compare(parsed.length, 12)
    compare(parsed[0].title, "Title 0")
    compare(parsed[0].articles.length, 2)
    compare(parsed[0].articles[0].link, "https://example.com/story")
    compare(parsed[0].articles[0].sourceNumber, 1)
    compare(parsed[0].articles[1].link, "https://second.example/story")
    compare(parsed[0].articles[1].sourceNumber, 2)
    compare(parsed[0].sections[0].label, "Summary")
    compare(parsed[0].sections[1].label, "Highlights")
    compare(parsed[0].sections[2].label, "Perspectives")
    compare(parsed[0].sections[3].label, "Timeline")
    compare(parsed[0].sections[0].items[0].paragraphs.length, 2)
    verify(parsed[0].sections[0].items[0].paragraphs[0].indexOf("&lt;b&gt;text&lt;/b&gt;") >= 0)
    verify(parsed[0].sections[0].items[0].paragraphs[0].indexOf("href=\"source:1\"") >= 0)
    verify(parsed[0].sections[0].items[0].paragraphs.join("").indexOf("https://") < 0)
    verify(parsed[0].sections[0].items[0].paragraphs.join("").indexOf("example.com#1") < 0)
    compare(parsed[0].sections[0].items[0].paragraphs[1], "Second paragraph")
    verify(parsed[0].sections[1].items[0].bullet)
    compare(parsed[0].sections[1].items[1].paragraphs[0], "Two.")
    compare(parsed[0].sections[3].items[0].meta, "Today")
    var quoteSection = parsed[0].sections.filter(function(section) { return section.label === "Quote" })[0]
    verify(quoteSection.items[0].quote)
    compare(quoteSection.items[0].meta, "Reporter · Interview")
    var batchId = "49f0f05f-29ef-4305-95f4-80ff479ef154"
    var invalidThrew = false
    var batchThrew = false
    compare(NewsModel.parseStoryResponse(JSON.stringify({ batchId: batchId, stories: [] })).stories.length, 0)
    try { NewsModel.parseStoryResponse(JSON.stringify({ batchId: batchId, stories: [{ title: "" }] })) } catch (e) { invalidThrew = true }
    try { NewsModel.parseStoryResponse(JSON.stringify({ stories: [{ title: "Valid" }] })) } catch (e) { batchThrew = true }
    verify(invalidThrew)
    verify(batchThrew)
  }

  function test_cache_helpers() {
    var batchId = "49f0f05f-29ef-4305-95f4-80ff479ef154"
    var categoryId = "93f2ac1c-e631-4609-888b-39d21ad8b980"
    var entry = { batchId: batchId, categoryId: categoryId }
    verify(NewsModel.cacheEntryIsCurrent(entry, batchId, categoryId))
    verify(!NewsModel.cacheEntryIsCurrent(entry, batchId, "67e5b545-b055-4202-92b8-c74152912619"))
    verify(!NewsModel.shouldQueueSameSlugRequest(false, batchId, batchId, categoryId, categoryId))
    verify(NewsModel.shouldQueueSameSlugRequest(true, batchId, batchId, categoryId, categoryId))
    verify(NewsModel.shouldQueueSameSlugRequest(false, batchId, batchId, categoryId, "67e5b545-b055-4202-92b8-c74152912619"))
    var update = NewsModel.nextCacheOrder(["a", "b", "c"], "d", 3)
    compare(update.order.join(","), "b,c,d")
    compare(update.evicted.join(","), "a")
  }

  function test_normalizeEnabled_deduplicates_and_rejects_paths() {
    var result = NewsModel.normalizeEnabled(["world", "world", "../bad", "__proto__", "tech"], ["world"])
    compare(result.length, 2)
    compare(result[0], "world")
    compare(result[1], "tech")
  }

  function test_https_validation() {
    verify(NewsModel.isHttpsUrl("https://example.com/story"))
    verify(!NewsModel.isHttpsUrl("http://example.com/story"))
    verify(!NewsModel.isHttpsUrl("javascript:alert(1)"))
    verify(!NewsModel.isHttpsUrl("https://example.com/a b"))
    verify(!NewsModel.isHttpsUrl("https://trusted.example@evil.example/story"))
    verify(!NewsModel.isHttpsUrl("https://127.0.0.1/story"))
    verify(!NewsModel.isHttpsUrl("https://127.1/story"))
    verify(!NewsModel.isHttpsUrl("https://0x7f.0.0.1/story"))
    compare(NewsModel.urlHost("https://News.Example.com/story"), "news.example.com")
  }
}
