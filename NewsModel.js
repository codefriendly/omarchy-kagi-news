.pragma library

var MAX_CATEGORIES = 250
var MAX_STORIES = 12
var MAX_ARTICLES = 24
var MAX_ARTICLE_SCAN = 128
var MAX_CITATIONS_PER_FIELD = 32
var MAX_READ_IDS = 500
var MAX_READ_BYTES = 65536
var UUID_RE = /^[0-9a-f]{8}-[0-9a-f]{4}-[1-5][0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$/i
var SLUG_RE = /^[^\/\\?#\u0000-\u001f\u007f]{1,100}$/

function isSafeSlug(value) {
  return SLUG_RE.test(value) && value !== "__proto__" && value !== "prototype" && value !== "constructor"
}

function cleanText(value, maxLength) {
  if (value === null || value === undefined) return ""
  var text = String(value).replace(/[\u0000-\u0008\u000b\u000c\u000e-\u001f\u007f]/g, " ")
  text = text.replace(/\s+/g, " ").trim()
  return text.substring(0, maxLength)
}

function cleanProse(value, maxLength) {
  if (value === null || value === undefined) return ""
  var raw = String(value).replace(/\r\n?/g, "\n")
  var paragraphs = raw.split(/\n\s*\n+/)
  var cleaned = []
  for (var i = 0; i < paragraphs.length; i++) {
    var paragraph = cleanText(paragraphs[i], maxLength)
    if (paragraph) cleaned.push(paragraph)
  }
  return cleaned.join("\n\n").substring(0, maxLength)
}

function httpsUrlParts(value) {
  var text = cleanText(value, 2048)
  var match = text.match(/^https:\/\/([A-Za-z0-9](?:[A-Za-z0-9.-]{0,251}[A-Za-z0-9])?)(?::443)?(?:[\/?#][^\s]*)?$/i)
  if (!match || match[1].indexOf(".") < 1 || match[1].indexOf("..") >= 0) return null
  if (/^(?:0x[0-9a-f]+|[0-9]+)(?:\.(?:0x[0-9a-f]+|[0-9]+))*$/i.test(match[1])) return null
  return { url: text, host: match[1].toLowerCase() }
}

function isHttpsUrl(value) {
  return httpsUrlParts(value) !== null
}

function urlHost(value) {
  var parts = httpsUrlParts(value)
  return parts ? parts.host : ""
}

function normalizedDomain(host) {
  var value = cleanText(host, 253).toLowerCase()
  return value.indexOf("www.") === 0 ? value.substring(4) : value
}

function citationDomain(reportedDomain, validatedHost) {
  var host = normalizedDomain(validatedHost)
  var reported = normalizedDomain(reportedDomain)
  if (/^[a-z0-9](?:[a-z0-9.-]{0,251}[a-z0-9])?$/.test(reported) && reported.indexOf(".") > 0 &&
      (host === reported || host.substring(host.length - reported.length - 1) === "." + reported)) return reported
  return host
}

function escapeStyledText(value) {
  return String(value).replace(/&/g, "&amp;").replace(/</g, "&lt;").replace(/>/g, "&gt;").replace(/"/g, "&quot;").replace(/'/g, "&#39;")
}

function escapeProse(value) {
  return escapeStyledText(value).replace(/\n\n/g, "<br><br>")
}

function formatCitations(value, maxLength, citations) {
  var text = cleanProse(value, maxLength)
  var pattern = /\[([^\]#]{1,253})#([0-9]{1,3})\]/g
  var html = ""
  var offset = 0
  var renderedCitations = 0
  var match
  while ((match = pattern.exec(text)) !== null) {
    var segment = text.substring(offset, match.index)
    var key = normalizedDomain(match[1]) + "#" + match[2]
    var citation = citations.byKey[key]
    if (citation && renderedCitations < MAX_CITATIONS_PER_FIELD && (!citation.article.sourceNumber && citations.ordered.length < MAX_ARTICLES || citation.article.sourceNumber)) {
      if (!citation.article.sourceNumber) {
        citation.article.sourceNumber = citations.nextNumber
        citations.nextNumber += 1
        citations.ordered.push(citation.article)
      }
      if (/\s$/.test(segment)) {
        html += escapeProse(segment.replace(/\s+$/, "")) + "&#160;"
      } else {
        html += escapeProse(segment)
        if (match.index === offset && html) html += "&#8239;"
      }
      html += "<a href=\"source:" + citation.article.sourceNumber + "\">[" + citation.article.sourceNumber + "]</a>"
      renderedCitations += 1
    } else {
      if (/^[.,;:!?]/.test(text.substring(pattern.lastIndex))) segment = segment.replace(/\s+$/, "")
      html += escapeProse(segment)
    }
    offset = pattern.lastIndex
  }
  html += escapeProse(text.substring(offset))
  return html.replace(/ +([.,;:!?])/g, "$1")
}

function parseJson(raw, maxLength) {
  if (typeof raw !== "string" || raw.length === 0) throw new Error("Empty response")
  if (raw.length > maxLength) throw new Error("Response too large")
  return JSON.parse(raw)
}

function parseCategoryResponse(raw) {
  var data = parseJson(raw, 262144)
  if (!data || !Array.isArray(data.categories)) throw new Error("Invalid category response")

  var seen = ({})
  var seenIds = ({})
  var result = []
  for (var i = 0; i < data.categories.length && i < MAX_CATEGORIES && result.length < MAX_CATEGORIES; i++) {
    var item = data.categories[i] || ({})
    var id = cleanText(item.id, 64)
    var slug = cleanText(item.categoryId, 100)
    var name = cleanText(item.categoryName, 120)
    if (!UUID_RE.test(id) || !isSafeSlug(slug) || !name || seen[slug] || seenIds[id]) continue
    seen[slug] = true
    seenIds[id] = true
    result.push({
      id: id,
      slug: slug,
      name: name,
      sourceLanguage: cleanText(item.sourceLanguage, 24),
      timestamp: Math.max(0, Number(item.timestamp) || 0),
      storyCount: Math.max(0, Math.min(MAX_STORIES, Number(item.clusterCount) || 0))
    })
  }
  if (result.length === 0) throw new Error("No valid categories")
  var batchId = cleanText(data.batchId, 64)
  if (!UUID_RE.test(batchId)) throw new Error("Invalid category batch")
  return {
    batchId: batchId,
    createdAt: cleanText(data.createdAt, 64),
    categories: result
  }
}

function parseCategories(raw) {
  return parseCategoryResponse(raw).categories
}

function parseArticle(item) {
  item = item || ({})
  var link = cleanText(item.link, 2048)
  var host = urlHost(link)
  if (!host) return null
  return {
    title: cleanText(item.title, 300),
    domain: normalizedDomain(host),
    citationDomain: citationDomain(item.domain, host),
    author: cleanText(item.author, 160),
    date: cleanText(item.date, 64),
    link: link
  }
}

function sectionItem(value, maxLength, citations, options) {
  if (typeof value !== "string" && typeof value !== "number") return null
  var text = formatCitations(value, maxLength, citations)
  if (!text) return null
  options = options || ({})
  return {
    paragraphs: text.split("<br><br>"),
    meta: cleanText(options.meta, 120),
    bullet: !!options.bullet,
    quote: !!options.quote
  }
}

function listSection(label, values, maxItems, maxLength, citations) {
  if (!Array.isArray(values)) return null
  var items = []
  for (var i = 0; i < values.length && i < maxItems * 4 && items.length < maxItems; i++) {
    var item = sectionItem(values[i], maxLength, citations, { bullet: true })
    if (item) items.push(item)
  }
  return items.length > 0 ? { label: label, items: items } : null
}

function proseSection(label, value, maxLength, citations) {
  var item = sectionItem(value, maxLength, citations)
  return item ? { label: label, items: [item] } : null
}

function buildSections(item, citations) {
  var sections = []
  function add(section) { if (section) sections.push(section) }

  add(proseSection("Summary", item.short_summary, 2400, citations))
  add(listSection("Highlights", item.talking_points, 8, 600, citations))

  if (Array.isArray(item.perspectives)) {
    var perspectives = []
    for (var i = 0; i < item.perspectives.length && i < 8; i++) {
      var perspective = item.perspectives[i] || ({})
      var perspectiveItem = sectionItem(perspective.text, 800, citations, { bullet: true })
      if (perspectiveItem) perspectives.push(perspectiveItem)
    }
    if (perspectives.length > 0) add({ label: "Perspectives", items: perspectives })
  }

  if (Array.isArray(item.timeline)) {
    var timeline = []
    for (var j = 0; j < item.timeline.length && j < 8; j++) {
      var event = item.timeline[j] || ({})
      var eventItem = sectionItem(event.content, 700, citations, { meta: event.date })
      if (eventItem) timeline.push(eventItem)
    }
    if (timeline.length > 0) add({ label: "Timeline", items: timeline })
  }

  var quoteAuthor = cleanText(item.quote_author, 100)
  var quoteAttribution = cleanText(item.quote_attribution, 120)
  var quoteMeta = quoteAuthor && quoteAttribution && quoteAuthor !== quoteAttribution ? quoteAuthor + " · " + quoteAttribution : (quoteAuthor || quoteAttribution)
  var quote = sectionItem(item.quote, 700, citations, {
    meta: quoteMeta,
    quote: true
  })
  if (quote) add({ label: "Quote", items: [quote] })

  add(proseSection("Historical background", item.historical_background, 1200, citations))
  add(listSection("Technical details", item.technical_details, 6, 700, citations))

  var businessItems = []
  var businessText = sectionItem(item.business_angle_text, 1000, citations)
  if (businessText) businessItems.push(businessText)
  var businessPoints = Array.isArray(item.business_angle_points) ? item.business_angle_points : item.business_angle
  var businessList = listSection("Business angle", businessPoints, 6, 600, citations)
  if (businessList) businessItems = businessItems.concat(businessList.items)
  if (businessItems.length > 0) add({ label: "Business angle", items: businessItems })

  add(listSection("Industry impact", item.industry_impact, 6, 700, citations))
  add(listSection("Scientific significance", item.scientific_significance, 6, 700, citations))
  add(listSection("International reactions", item.international_reactions, 6, 700, citations))
  add(listSection("Performance statistics", item.performance_statistics, 6, 500, citations))
  add(proseSection("Humanitarian impact", item.humanitarian_impact, 1000, citations))
  add(listSection("Travel advisory", item.travel_advisory, 6, 600, citations))
  add(listSection("What you can do", item.user_action_items, 6, 600, citations))
  add(proseSection("Did you know?", item.did_you_know, 800, citations))
  return sections.slice(0, 16)
}

function parseStoryResponse(raw) {
  var data = parseJson(raw, 1048576)
  if (!data || !Array.isArray(data.stories)) throw new Error("Invalid story response")

  var result = []
  for (var i = 0; i < data.stories.length && i < MAX_STORIES * 2 && result.length < MAX_STORIES; i++) {
    var item = data.stories[i] || ({})
    var title = cleanText(item.title, 400)
    if (!title) continue
    var articles = []
    var citationCounts = ({})
    var citations = { byKey: ({}), nextNumber: 1, ordered: [] }
    var source = Array.isArray(item.articles) ? item.articles : []
    for (var j = 0; j < source.length && j < MAX_ARTICLE_SCAN * 2 && articles.length < MAX_ARTICLE_SCAN; j++) {
      var article = parseArticle(source[j])
      if (!article) continue
      citationCounts[article.citationDomain] = (citationCounts[article.citationDomain] || 0) + 1
      article.citationKey = article.citationDomain + "#" + citationCounts[article.citationDomain]
      article.sourceNumber = 0
      citations.byKey[article.citationKey] = { article: article }
      articles.push(article)
    }
    var sections = buildSections(item, citations)
    for (var k = 0; k < articles.length && citations.ordered.length < MAX_ARTICLES; k++) {
      if (articles[k].sourceNumber) continue
      articles[k].sourceNumber = citations.nextNumber
      citations.nextNumber += 1
      citations.ordered.push(articles[k])
    }
    result.push({
      id: cleanText(item.id, 100) || ("story-" + i),
      emoji: cleanText(item.emoji, 16),
      title: title,
      category: cleanText(item.category, 100),
      location: cleanText(item.location, 160),
      sections: sections,
      articles: citations.ordered
    })
  }
  if (data.stories.length > 0 && result.length === 0) throw new Error("No valid stories")
  var batchId = cleanText(data.batchId, 64)
  if (!UUID_RE.test(batchId)) throw new Error("Invalid story batch")
  return {
    batchId: batchId,
    stories: result
  }
}

function parseStories(raw) {
  return parseStoryResponse(raw).stories
}

function normalizeEnabled(value, fallback) {
  var source = Array.isArray(value) ? value : fallback
  var result = []
  var seen = ({})
  for (var i = 0; i < source.length && result.length < 24; i++) {
    var slug = cleanText(source[i], 100)
    if (!isSafeSlug(slug) || seen[slug]) continue
    seen[slug] = true
    result.push(slug)
  }
  return result.length > 0 ? result : fallback.slice(0)
}

function cacheEntryIsCurrent(entry, batchId, categoryId) {
  return !!entry && UUID_RE.test(batchId || "") && UUID_RE.test(categoryId || "") && entry.batchId === batchId && entry.categoryId === categoryId
}

function shouldQueueSameSlugRequest(forceRefresh, runningBatchId, latestBatchId, runningCategoryId, latestCategoryId) {
  return !!forceRefresh || runningBatchId !== latestBatchId || runningCategoryId !== latestCategoryId
}

function nextCacheOrder(order, slug, maxItems) {
  var source = Array.isArray(order) ? order : []
  var next = []
  for (var i = 0; i < source.length; i++) if (source[i] !== slug) next.push(source[i])
  next.push(slug)
  var evicted = []
  while (next.length > maxItems) evicted.push(next.shift())
  return { order: next, evicted: evicted }
}

function parseReadIds(raw) {
  if (raw.length > MAX_READ_BYTES) return []
  var data
  try { data = JSON.parse(raw) } catch (e) { return [] }
  if (!Array.isArray(data)) return []
  return data.filter(function(id) { return typeof id === "string" && UUID_RE.test(id) }).slice(-MAX_READ_IDS)
}

function updateReadIds(ids, id, read) {
  var next = ids.filter(function(item) { return item !== id })
  if (read && UUID_RE.test(id)) next.push(id)
  return next.slice(-MAX_READ_IDS)
}

function enabledCategoryRecords(categories, enabledSlugs) {
  var bySlug = ({})
  for (var i = 0; i < categories.length; i++) bySlug[categories[i].slug] = categories[i]
  var result = []
  for (var j = 0; j < enabledSlugs.length; j++) {
    if (bySlug[enabledSlugs[j]]) result.push(bySlug[enabledSlugs[j]])
  }
  return result
}

function filteredAvailableCategories(categories, query, enabledSlugs) {
  var needle = cleanText(query, 100).toLowerCase()
  var enabled = ({})
  var result = []
  for (var i = 0; i < enabledSlugs.length; i++) enabled["$" + enabledSlugs[i]] = true
  for (var j = 0; j < categories.length; j++) {
    var item = categories[j]
    if (enabled["$" + item.slug]) continue
    if (needle && item.name.toLowerCase().indexOf(needle) < 0 && item.slug.toLowerCase().indexOf(needle) < 0) continue
    result.push({ id: item.id, slug: item.slug, name: item.name, storyCount: item.storyCount })
  }
  result.sort(function(a, b) { return a.name.localeCompare(b.name) })
  return result
}
