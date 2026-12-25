import QtQuick
import Quickshell
import Quickshell.Io

// Events from a Notion database for irori's calendar (`calendarEvents`), and the calls behind the AI tools.
// Token: the Secret Service (`secret-tool … service irori-notion-calendar`), else ~/.config/qs/notion-token.
// Kept in memory once read; never in settings.json or argv. The last sync is cached, so it works offline.
QtObject {
  id: s
  required property var api

  readonly property string apiBase: (api.settings.apiBase || "https://api.notion.com").replace(/\/$/, "")   // tests: tools/mock-api.py
  readonly property string dbId: (api.settings.dbId ?? "").trim()
  readonly property string dateProp: (api.settings.dateProp ?? "").trim() || "Date"
  readonly property string titleProp: (api.settings.titleProp ?? "").trim() || "Name"
  readonly property int interval: ({ "1 min": 60, "5 min": 300, "15 min": 900, "1 h": 3600 })[api.settings.interval] ?? 300

  property var calendarEvents: []   // [{ id, title, start, url }]
  property string status: ""        // "" (not synced yet) | "ok" | what is wrong
  property double syncedAt: 0
  property bool busy: false
  property bool again: false

  // ---- Token ----
  property string token: ""
  property int gen: 0               // goes up with every new token or database: older replies are dropped
  property var waiting: []
  function withToken(f) {
    if (token) { f(); return; }
    waiting = waiting.concat([f]);
    if (!lookup.running) lookup.running = true;
  }
  property Process lookup: Process {
    property string out: ""
    command: ["sh", "-c", "secret-tool lookup service irori-notion-calendar 2>/dev/null"]
    stdout: StdioCollector { onStreamFinished: s.lookup.out = text.trim() }
    onExited: {
      let t = out;
      out = "";
      if (!t) { s.tokenFile.reload(); t = (s.tokenFile.text() || "").trim(); }
      s.token = t;
      const q = s.waiting; s.waiting = [];
      for (const f of q) f();
    }
  }
  property FileView tokenFile: FileView {
    path: Quickshell.env("HOME") + "/.config/qs/notion-token"
    blockAllReads: true
    printErrors: false
  }
  function secretChanged() { token = ""; restart(); }

  // ---- HTTP ----
  // done(data, "") on success, done(null, why) otherwise.
  function send(method, path, body, done) {
    withToken(() => {
      if (!token) { done(null, "Add an integration token in the settings."); return; }
      const x = new XMLHttpRequest();
      x.open(method, apiBase + "/v1/" + path);
      x.setRequestHeader("Authorization", "Bearer " + token);
      x.setRequestHeader("Notion-Version", "2022-06-28");
      if (body) x.setRequestHeader("Content-Type", "application/json");
      x.onreadystatechange = () => {
        if (x.readyState !== XMLHttpRequest.DONE) return;
        let j = null;
        try { j = JSON.parse(x.responseText); } catch (e) {}
        if (x.status === 200 && j) { done(j, ""); return; }
        if (x.status === 401) token = "";   // read it again next time: it may have been replaced
        done(null, x.status === 401 ? "Token not accepted (HTTP 401)"
          : x.status === 403 ? "The integration may not do this (HTTP 403). Check its capabilities in Notion."
          : x.status === 404 ? "Not found. Is the database connected to the integration? (HTTP 404)"
          : x.status === 0 ? "Could not reach Notion"
          : "HTTP " + x.status + (j?.message ? ": " + j.message : ""));
      };
      x.send(body ? JSON.stringify(body) : undefined);
    });
  }

  // ---- Events ----
  function event(page) {
    const p = page.properties ?? {};
    return { id: page.id, title: (p[titleProp]?.title ?? []).map(t => t.plain_text).join(""),
             start: p[dateProp]?.date?.start ?? "", end: p[dateProp]?.date?.end ?? "", url: page.url ?? "" };
  }
  // words / from / to (YYYY-MM-DD) may each be empty.
  function query(words, from, to, limit, done) {
    if (!dbId) { done(null, "Set the database ID in the settings."); return; }
    const and = [];
    if (words) and.push({ property: titleProp, title: { contains: words } });
    if (from) and.push({ property: dateProp, date: { on_or_after: from } });
    if (to) and.push({ property: dateProp, date: { on_or_before: to } });
    const body = { page_size: limit, sorts: [{ property: dateProp, direction: "descending" }] };
    if (and.length) body.filter = { and };
    send("POST", "databases/" + encodeURIComponent(dbId) + "/query", body, (j, why) =>
      done(j && { events: (j.results ?? []).map(event), more: j.has_more === true }, why));
  }

  // shortcut: one page (100 rows), newest first, from a month back to three months ahead. Newest first keeps today and the days ahead inside the page even when the database has many past rows.
  // Paginate with next_cursor if that's too narrow.
  function sync() {
    if (!dbId) { status = ""; return; }
    if (busy) { again = true; return; }
    busy = true;
    const g = gen, now = new Date();
    const day = m => Qt.formatDate(new Date(now.getFullYear(), now.getMonth() + m, 1), "yyyy-MM-dd");
    query("", day(-1), day(3), 100, (r, why) => {
      busy = false;
      if (g === gen) {
        status = why || "ok";
        if (r) {
          calendarEvents = r.events.filter(e => e.start);
          syncedAt = Date.now();
          cache.setText(JSON.stringify({ dbId: dbId, events: calendarEvents }));
        }
      }
      if (again) { again = false; sync(); }
    });
  }
  function restart() { gen++; sync(); }
  onDbIdChanged: { calendarEvents = []; load(); restart(); }
  onDatePropChanged: restart()
  onTitlePropChanged: restart()

  readonly property string cacheDir: Quickshell.env("HOME") + "/.cache/irori"
  property FileView cache: FileView {
    path: s.cacheDir + "/notion-calendar.json"
    blockAllReads: true
    printErrors: false
  }
  function load() {
    cache.reload();
    try {
      const c = JSON.parse(cache.text());
      if (c.dbId === dbId) calendarEvents = c.events;
    } catch (e) {}
  }

  // Low battery mode pauses the timer; the calendar then syncs when it opens (api.active).
  property Timer timer: Timer {
    running: s.dbId !== "" && !s.api.pauseSync
    repeat: true
    interval: s.interval * 1000
    onTriggered: s.sync()
  }
  property Connections opened: Connections {
    target: s.api
    function onActiveChanged() { if (s.api.active && s.api.pauseSync) s.sync(); }
  }
  Component.onCompleted: { load(); sync(); }

  // ---- Writing (AI tools) ----
  // "YYYY-MM-DD" stays a day; "YYYY-MM-DDTHH:mm" is local time and gets this machine's offset. "" if neither.
  function notionDate(v) {
    const m = /^(\d{4})-(\d{2})-(\d{2})(?:T(\d{2}):(\d{2}))?$/.exec(v ?? "");
    if (!m) return "";
    if (m[4] === undefined) return v;
    const off = -new Date(+m[1], m[2] - 1, +m[3], +m[4], +m[5]).getTimezoneOffset();
    const two = n => String(n).padStart(2, "0");
    return v + ":00" + (off < 0 ? "-" : "+") + two(Math.floor(Math.abs(off) / 60)) + ":" + two(Math.abs(off) % 60);
  }
  // Notion properties from tool arguments, or a string saying what is wrong.
  function properties(args) {
    const out = {};
    if (args.title !== undefined) out[titleProp] = { title: [{ text: { content: args.title } }] };
    if (args.start !== undefined) {
      const date = { start: notionDate(args.start) };
      if (args.end) date.end = notionDate(args.end);
      if (!date.start || date.end === "") return "start and end must be YYYY-MM-DD or YYYY-MM-DDTHH:mm";
      out[dateProp] = { date };
    } else if (args.end !== undefined) return "end needs start";
    return out;
  }
  function written(j, why, reply) {
    if (!j) { reply({ error: why }); return; }
    sync();
    reply({ data: event(j) });
  }
  function add(args, reply) {
    const p = properties(args);
    if (!dbId) reply({ error: "Set the database ID in the settings." });
    else if (typeof p === "string") reply({ error: p });
    else send("POST", "pages", { parent: { database_id: dbId }, properties: p }, (j, why) => written(j, why, reply));
  }
  // Only pages of the calendar database: the integration may see others.
  function update(args, reply) {
    const p = properties(args);
    const bare = v => String(v ?? "").replace(/-/g, "").toLowerCase();
    if (typeof p === "string") { reply({ error: p }); return; }
    if (!Object.keys(p).length) { reply({ error: "nothing to change" }); return; }
    if (!/^[0-9a-f]{32}$/.test(bare(args.id))) { reply({ error: "id is not a Notion page id" }); return; }
    send("GET", "pages/" + bare(args.id), null, (page, why) => {
      if (!page) reply({ error: why });
      else if (bare(page.parent?.database_id) !== bare(dbId)) reply({ error: "that page is not in the calendar database" });
      else send("PATCH", "pages/" + bare(args.id), { properties: p }, (j, w) => written(j, w, reply));
    });
  }
}
