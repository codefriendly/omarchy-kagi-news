import assert from "node:assert/strict";
import fs from "node:fs";
import vm from "node:vm";

const source = fs.readFileSync(new URL("../NewsModel.js", import.meta.url), "utf8")
  .replace(/^\.pragma library\s*/u, "");
const model = {};
vm.createContext(model);
vm.runInContext(source, model, { filename: "NewsModel.js" });

const categoryRaw = JSON.stringify({
  batchId: "49f0f05f-29ef-4305-95f4-80ff479ef154",
  createdAt: "2026-09-14T12:00:09.921Z",
  categories: [
  { id: "93f2ac1c-e631-4609-888b-39d21ad8b980", categoryId: "world", categoryName: "World", clusterCount: 99, sourceLanguage: "en", timestamp: 1789371778 },
  { id: "93f2ac1c-e631-4609-888b-39d21ad8b980", categoryId: "world", categoryName: "Duplicate", clusterCount: 2 },
  { id: "not-a-uuid", categoryId: "bad", categoryName: "Bad" },
  { id: "93f2ac1c-e631-4609-888b-39d21ad8b980", categoryId: "duplicate-id", categoryName: "Duplicate UUID" },
  { id: "67e5b545-b055-4202-92b8-c74152912619", categoryId: "__proto__", categoryName: "Reserved" },
  { id: "67e5b545-b055-4202-92b8-c74152912619", categoryId: "../science", categoryName: "Traversal" }
] });
const categoryResponse = model.parseCategoryResponse(categoryRaw);
const categories = model.parseCategories(categoryRaw);
assert.equal(categoryResponse.batchId, "49f0f05f-29ef-4305-95f4-80ff479ef154");
assert.equal(categoryResponse.createdAt, "2026-09-14T12:00:09.921Z");
assert.equal(categories.length, 1);
assert.equal(categories[0].name, "World");
assert.equal(categories[0].storyCount, 12);
assert.equal(categories[0].timestamp, 1789371778);
assert.throws(() => model.parseCategoryResponse(JSON.stringify({ categories: JSON.parse(categoryRaw).categories })), /Invalid category batch/);
const categorySet = [
  categories[0],
  { id: "67e5b545-b055-4202-92b8-c74152912619", slug: "science", name: "Science", storyCount: 3 },
  { id: "ae0172d8-9d70-4cf2-9faa-e63895782a88", slug: "business", name: "Business", storyCount: 6 }
];
assert.deepEqual(Array.from(model.enabledCategoryRecords(categorySet, ["science", "world"]), item => item.slug), ["science", "world"]);
const filtered = model.filteredAvailableCategories(categorySet, "sci", ["world"]);
assert.equal(filtered.length, 1);
assert.equal(filtered[0].slug, "science");
const available = model.filteredAvailableCategories(categorySet, "", ["science", "world"]);
assert.deepEqual(Array.from(available, item => item.slug), ["business"]);

const storyInput = [];
for (let i = 0; i < 20; i++) storyInput.push({
  id: `story-${i}`,
  title: `Title\u0000 ${i}`,
  short_summary: " Summary <b>text</b> [example.com#1]\n\nSecond paragraph ",
  talking_points: ["One [example.com#1]", "Two [missing.example#1][also.missing#1].", "Later [second.example#1]"],
  perspectives: [{ text: "Perspective [example.com#1]", sources: [] }],
  timeline: [{ date: "Today", content: "Event [example.com#1]" }],
  scientific_significance: ["Significance"],
  quote: "Quoted words",
  quote_author: "Reporter",
  quote_attribution: "Interview",
  business_angle: ["Business point"],
  business_angle_points: ["Business point"],
  articles: [
    { title: "Second", domain: "second.example", link: "https://second.example/story" },
    { title: "Good", domain: "example.com", link: "https://example.com/story" },
    { title: "Bad", domain: "bad.example", link: "javascript:alert(1)" }
  ]
});
const currentBatchId = "49f0f05f-29ef-4305-95f4-80ff479ef154";
const storyRaw = JSON.stringify({ batchId: currentBatchId, stories: storyInput });
const storyResponse = model.parseStoryResponse(storyRaw);
const stories = model.parseStories(storyRaw);
assert.equal(storyResponse.batchId, "49f0f05f-29ef-4305-95f4-80ff479ef154");
assert.equal(stories.length, 12);
assert.equal(stories[0].title, "Title 0");
assert.equal(stories[0].articles.length, 2);
assert.equal(stories[0].articles[0].link, "https://example.com/story");
assert.equal(stories[0].articles[0].sourceNumber, 1);
assert.equal(stories[0].articles[1].link, "https://second.example/story");
assert.equal(stories[0].articles[1].sourceNumber, 2);
const sectionLabels = Array.from(stories[0].sections, section => section.label);
assert.deepEqual(sectionLabels.slice(0, 4), ["Summary", "Highlights", "Perspectives", "Timeline"]);
assert.equal(sectionLabels.filter(label => label === "Business angle").length, 1);
assert.ok(sectionLabels.includes("Scientific significance"));
const summaryParagraphs = stories[0].sections[0].items[0].paragraphs;
assert.equal(summaryParagraphs.length, 2);
assert.match(summaryParagraphs[0], /Summary &lt;b&gt;text&lt;\/b&gt;&#160;<a href="source:1">\[1\]<\/a>/);
assert.equal(summaryParagraphs[1], "Second paragraph");
assert.doesNotMatch(summaryParagraphs.join(""), /https:\/\//);
assert.doesNotMatch(summaryParagraphs.join(""), /example\.com#1/);
assert.equal(stories[0].sections[1].items[0].bullet, true);
assert.equal(stories[0].sections[1].items[1].paragraphs[0], "Two.");
assert.equal(stories[0].sections[3].items[0].meta, "Today");
const quoteSection = stories[0].sections.find(section => section.label === "Quote");
assert.equal(quoteSection.items[0].quote, true);
assert.equal(quoteSection.items[0].meta, "Reporter · Interview");
const lateArticles = Array.from({ length: 30 }, (_, index) => ({
  title: `Source ${index + 1}`,
  domain: `source${index + 1}.example`,
  link: `https://source${index + 1}.example/story`
}));
const lateStory = model.parseStories(JSON.stringify({
  batchId: currentBatchId,
  stories: [{ title: "Late citation", short_summary: "Resolved [source30.example#1].", articles: lateArticles }]
}))[0];
assert.match(lateStory.sections[0].items[0].paragraphs[0], /href="source:1">\[1\]<\/a>/);
assert.equal(lateStory.articles[0].domain, "source30.example");
const denseStory = model.parseStories(JSON.stringify({
  batchId: currentBatchId,
  stories: [{
    title: "Dense citations",
    short_summary: Array(40).fill("[example.com#1]").join(""),
    articles: [{ title: "Good", domain: "example.com", link: "https://example.com/" + "&".repeat(1900) }]
  }]
}))[0];
const denseHtml = denseStory.sections[0].items[0].paragraphs.join("");
assert.equal((denseHtml.match(/<a /g) || []).length, 32);
assert.ok(denseHtml.length < 1500);
assert.doesNotMatch(denseHtml, /https:\/\//);
assert.equal(model.parseStoryResponse(JSON.stringify({ batchId: currentBatchId, stories: [] })).stories.length, 0);
assert.throws(() => model.parseStoryResponse(JSON.stringify({ batchId: currentBatchId, stories: [{ title: "" }] })), /No valid stories/);
assert.throws(() => model.parseStoryResponse(JSON.stringify({ stories: [{ title: "Valid" }] })), /Invalid story batch/);

const currentEntry = {
  batchId: currentBatchId,
  categoryId: "93f2ac1c-e631-4609-888b-39d21ad8b980"
};
assert.equal(model.cacheEntryIsCurrent(currentEntry, currentEntry.batchId, currentEntry.categoryId), true);
assert.equal(model.cacheEntryIsCurrent(currentEntry, currentEntry.batchId, "67e5b545-b055-4202-92b8-c74152912619"), false);
assert.equal(model.shouldQueueSameSlugRequest(false, currentEntry.batchId, currentEntry.batchId, currentEntry.categoryId, currentEntry.categoryId), false);
assert.equal(model.shouldQueueSameSlugRequest(true, currentEntry.batchId, currentEntry.batchId, currentEntry.categoryId, currentEntry.categoryId), true);
assert.equal(model.shouldQueueSameSlugRequest(false, currentEntry.batchId, "67e5b545-b055-4202-92b8-c74152912619", currentEntry.categoryId, currentEntry.categoryId), true);
assert.equal(model.shouldQueueSameSlugRequest(false, currentEntry.batchId, currentEntry.batchId, currentEntry.categoryId, "67e5b545-b055-4202-92b8-c74152912619"), true);
const cacheOrder = model.nextCacheOrder(["a", "b", "c"], "d", 3);
assert.deepEqual(Array.from(cacheOrder.order), ["b", "c", "d"]);
assert.deepEqual(Array.from(cacheOrder.evicted), ["a"]);

assert.deepEqual(Array.from(model.normalizeEnabled(["world", "world", "../bad", "__proto__", "tech"], ["world"])), ["world", "tech"]);
assert.equal(model.isHttpsUrl("https://example.com/story"), true);
assert.equal(model.urlHost("https://News.Example.com/story"), "news.example.com");
assert.equal(model.isHttpsUrl("http://example.com/story"), false);
assert.equal(model.isHttpsUrl("javascript:alert(1)"), false);
assert.equal(model.isHttpsUrl("https://example.com/a b"), false);
assert.equal(model.isHttpsUrl("https://trusted.example@evil.example/story"), false);
assert.equal(model.isHttpsUrl("https://127.0.0.1/story"), false);
assert.equal(model.isHttpsUrl("https://127.1/story"), false);
assert.equal(model.isHttpsUrl("https://0x7f.0.0.1/story"), false);
assert.equal(model.isHttpsUrl("https://[::1]/story"), false);
assert.throws(() => model.parseStories(" ".repeat(1048577)), /Response too large/);

const readId = (n) => `9bf0aeb3-79a9-43d5-ba86-${String(n).padStart(12, "0")}`;
assert.equal(model.parseReadIds("").length, 0);
assert.equal(model.parseReadIds("{broken").length, 0);
assert.equal(model.parseReadIds("null").length, 0);
assert.deepEqual(Array.from(model.parseReadIds(JSON.stringify([readId(1), 7, null, "story-0"]))), [readId(1)]);
assert.deepEqual(Array.from(model.updateReadIds([readId(1), readId(2)], readId(1), true)), [readId(2), readId(1)]);
assert.deepEqual(Array.from(model.updateReadIds([readId(1), readId(2)], readId(1), false)), [readId(2)]);
assert.equal(model.updateReadIds([], "story-0", true).length, 0);
const fullRead = Array.from({ length: 500 }, (_, n) => readId(n));
const cappedRead = model.updateReadIds(fullRead, readId(500), true);
assert.equal(cappedRead.length, 500);
assert.equal(cappedRead[0], readId(1));
assert.equal(cappedRead[499], readId(500));

assert.ok(JSON.stringify(fullRead).length < model.MAX_READ_BYTES);
const paddedRead = JSON.stringify([readId(1)]).padEnd(model.MAX_READ_BYTES);
assert.equal(model.parseReadIds(paddedRead).length, 1);
assert.equal(model.parseReadIds(paddedRead + " ").length, 0);

const hostile = '<img src="https://evil.example/x.png"><a href="file:///etc/passwd">x</a> [a.com#1]';
const hostileStory = model.parseStoryResponse(JSON.stringify({
  batchId: "4e7e31d9-da82-4659-b2fa-b854b607cba0",
  stories: [{
    title: hostile, short_summary: hostile, talking_points: [hostile], quote: hostile, quote_author: hostile,
    timeline: [{ date: hostile, content: hostile }], perspectives: [{ text: hostile }],
    articles: [
      { link: "https://a.com/1", domain: "a.com", title: hostile },
      { link: "javascript:alert(1)", domain: "b.com" },
      { link: "file:///etc/passwd", domain: "c.com" }
    ]
  }]
})).stories[0];
const hostileMarkup = JSON.stringify(hostileStory.sections.map((s) => s.items.map((i) => i.paragraphs)));
assert.deepEqual([...new Set(JSON.parse(hostileMarkup).flat(2).join("").match(/<[^>]*>/g))].sort(), ["</a>", '<a href="source:1">']);
assert.deepEqual(Array.from(hostileStory.articles, (a) => a.link), ["https://a.com/1"]);

console.log("NewsModel tests passed");
