(() => {
  const de = (navigator.language || "").toLowerCase().startsWith("de");
  const t = (en, deText) => (de ? deText : en);

  if (de) {
    document.documentElement.lang = "de";
    document.getElementById("brand").textContent = "KioskSettings";
    document.getElementById("subtitle").textContent =
      "Versionen · Quirks · Konfiguration · Bildschirm";
    document.getElementById("tab-update").textContent = "Versionen";
    document.getElementById("tab-quirks").textContent = "Quirks";
    document.getElementById("tab-config").textContent = "Konfiguration";
    document.getElementById("tab-display").textContent = "Bildschirm";
    document.getElementById("update-title").textContent = "Versionen & Update";
    document.getElementById("update-lead").textContent =
      "Installierte Versionen und Update-Quellen.";
    document.getElementById("btn-update").textContent = "Update starten";
    document.getElementById("btn-diagnostics").textContent = "Diagnose starten";
    document.getElementById("quirks-title").textContent = "Quirks";
    document.getElementById("quirks-lead").textContent =
      "Katalog-Pakete vom Quirks-Kanal. Aktivieren, konfigurieren oder Katalog aktualisieren.";
    document.getElementById("lbl-search").textContent = "Suche";
    document.getElementById("quirk-search").placeholder = "Nach ID oder Name filtern";
    document.getElementById("btn-quirks-update").textContent = "Aktivierte updaten";
    document.getElementById("btn-catalog-update").textContent = "Katalog aktualisieren";
    document.getElementById("lbl-channel").textContent = "Kanal";
    document.getElementById("btn-channel-manage").textContent = "Verwalten";
    document.getElementById("lbl-channel-id").textContent = "Id";
    document.getElementById("lbl-channel-name").textContent = "Name";
    document.getElementById("lbl-channel-url").textContent = "Git-URL";
    document.getElementById("btn-channel-add").textContent = "Kanal speichern";
    document.getElementById("btn-channel-remove").textContent = "Auswahl entfernen";
    document.getElementById("btn-import").textContent = "Quirk importieren";
    document.getElementById("lbl-import-kind").textContent = "Quelle";
    document.getElementById("lbl-import-src").textContent = "URL oder Pfad";
    document.getElementById("lbl-import-branch").textContent = "Git-Branch";
    document.getElementById("import-branch").placeholder = "main";
    document.getElementById("btn-import-run").textContent = "Import ausführen";
    document.getElementById("th-name").textContent = "Name";
    document.getElementById("th-cat").textContent = "Katalog";
    document.getElementById("th-inst").textContent = "Installiert";
    document.getElementById("th-en").textContent = "Aktiv";
    document.getElementById("config-title").textContent = "Konfiguration";
    document.getElementById("config-lead").textContent =
      "Kern-Einstellungen. Quirk-Felder nur, wenn das Quirk konfigurierbare Optionen hat.";
    document.getElementById("core-heading").textContent = "Kern";
    document.getElementById("btn-config-save").textContent = "Speichern";
    document.getElementById("btn-config-export").textContent = "Exportieren";
    document.getElementById("btn-config-import").textContent = "Importieren";
    document.getElementById("display-title").textContent = "Bildschirm";
    document.getElementById("display-lead").textContent =
      "Monitor drehen. Touch-Matrix folgt wenn möglich.";
    document.getElementById("lbl-orientation").textContent = "Ausrichtung";
    document.querySelector('.ad-orient-label[data-orient="normal"]').textContent = "Querformat";
    document.querySelector('.ad-orient-label[data-orient="left"]').textContent = "Hochformat links";
    document.querySelector('.ad-orient-label[data-orient="right"]').textContent =
      "Hochformat rechts";
    document.querySelector('.ad-orient-label[data-orient="inverted"]').textContent = "Kopfüber";
    document.getElementById("btn-advanced").textContent = "Erweitert";
  }

  function tokenFromLocation() {
    const hash = new URLSearchParams((location.hash || "").replace(/^#/, ""));
    const q = new URLSearchParams(location.search || "");
    return hash.get("token") || q.get("token") || sessionStorage.getItem("ad_token") || "";
  }

  let token = tokenFromLocation();
  if (token) {
    sessionStorage.setItem("ad_token", token);
    if (location.hash || location.search.includes("token=")) {
      history.replaceState(null, "", location.pathname);
    }
  }

  const conn = document.getElementById("connStatus");
  let quirksCache = [];
  let schemasCache = [];
  let activeQuirkConfig = null;
  let lastSystem = null;
  let advancedOn = false;
  let busy = false;

  async function api(path, opts = {}) {
    if (!token) {
      throw new Error(
        t(
          "Missing API token. Relaunch Settings from Tools.",
          "API-Token fehlt. Einstellungen erneut aus Tools starten."
        )
      );
    }
    const headers = Object.assign(
      { Authorization: "Bearer " + token, Accept: "application/json" },
      opts.headers || {}
    );
    if (opts.body && !headers["Content-Type"]) headers["Content-Type"] = "application/json";
    const res = await fetch(path, Object.assign({}, opts, { headers }));
    const text = await res.text();
    let data = null;
    try {
      data = text ? JSON.parse(text) : null;
    } catch (_) {
      data = { raw: text };
    }
    if (!res.ok) throw new Error((data && data.error) || res.statusText || "request failed");
    return data;
  }

  function setStatus(text, tone) {
    conn.textContent = text;
    conn.dataset.tone = tone || "";
  }

  function log(el, msg) {
    const stamp = new Date().toLocaleTimeString();
    el.textContent += `[${stamp}] ${msg}\n`;
    el.scrollTop = el.scrollHeight;
  }

  function fmtBytes(n) {
    if (n == null) return "—";
    const u = ["B", "KB", "MB", "GB", "TB"];
    let i = 0;
    let v = Number(n);
    while (v >= 1024 && i < u.length - 1) {
      v /= 1024;
      i++;
    }
    return `${v.toFixed(i ? 1 : 0)} ${u[i]}`;
  }

  function setBusy(on) {
    busy = on;
    document.body.classList.toggle("ad-busy", on);
  }

  async function followJob(jobId, logEl, onDone) {
    let offset = 0;
    log(logEl, t(`Job ${jobId} running…`, `Job ${jobId} läuft…`));
    for (;;) {
      const job = await api(`/api/jobs/${encodeURIComponent(jobId)}?offset=${offset}`);
      if (job.log) {
        logEl.textContent += job.log;
        logEl.scrollTop = logEl.scrollHeight;
      }
      offset = job.log_offset || offset;
      if (job.status === "running" || job.status == null) {
        await new Promise((r) => setTimeout(r, 700));
        continue;
      }
      if (job.ok) {
        log(logEl, t("Finished OK", "Fertig"));
      } else {
        const code = job.code != null ? ` (exit ${job.code})` : "";
        log(logEl, t(`Finished with errors${code}`, `Mit Fehlern beendet${code}`));
        if (job.error) log(logEl, String(job.error));
      }
      if (onDone) await onDone(job);
      break;
    }
  }

  function showTab(name) {
    document.querySelectorAll(".ad-tab").forEach((b) => b.setAttribute("aria-selected", "false"));
    document.querySelectorAll(".ad-panel").forEach((p) => p.classList.remove("active"));
    const tab = document.querySelector(`.ad-tab[data-tab="${name}"]`);
    if (tab) tab.setAttribute("aria-selected", "true");
    document.getElementById("panel-" + name).classList.add("active");
  }

  document.querySelectorAll(".ad-tab").forEach((btn) => {
    btn.addEventListener("click", () => showTab(btn.dataset.tab));
  });

  function updateAdvancedButton() {
    const btn = document.getElementById("btn-advanced");
    btn.textContent = advancedOn
      ? t("Advanced: on", "Erweitert: an")
      : t("Advanced: off", "Erweitert: aus");
    btn.classList.toggle("ad-btn-danger", advancedOn);
  }

  function setChannelManageOpen(open) {
    const box = document.getElementById("channel-manage");
    const btn = document.getElementById("btn-channel-manage");
    if (!box || !btn) return;
    box.hidden = !open;
    btn.setAttribute("aria-expanded", open ? "true" : "false");
  }

  function applyAdvancedVisibility() {
    updateAdvancedButton();
    const tools = document.getElementById("dev-tools");
    const channelBar = document.getElementById("channel-bar");
    if (!advancedOn) {
      tools.hidden = true;
      if (channelBar) channelBar.hidden = true;
      setImportOpen(false);
      setChannelManageOpen(false);
    } else {
      tools.hidden = false;
      if (channelBar) channelBar.hidden = false;
    }
  }

  async function refreshSystem() {
    const s = await api("/api/system");
    lastSystem = s;
    advancedOn = Boolean(s.advanced_mode);
    applyAdvancedVisibility();
    const grid = document.getElementById("sys-grid");
    const rows = [
      [t("Kiosk", "Kiosk"), s.kiosk_version],
      [t("Board", "Board"), s.board_version],
      [t("Darts-Hub", "Darts-Hub"), s.darts_hub],
      [t("OS", "OS"), s.os],
      [t("Kernel", "Kernel"), s.kernel],
      [t("Host", "Host"), s.hostname],
      [t("Board channel", "Board-Kanal"), s.track || "stable"],
      [t("Kiosk repo", "Kiosk-Repo"), s.repo_url],
      [t("Disk free", "Frei"), `${fmtBytes(s.disk_free)} / ${fmtBytes(s.disk_total)}`],
      [
        t("Memory", "RAM"),
        s.mem_available != null
          ? `${fmtBytes(s.mem_available)} free / ${fmtBytes(s.mem_total)}`
          : "—",
      ],
    ];
    grid.innerHTML = rows
      .map(([k, v]) => `<tr><th scope="row">${k}</th><td>${v ?? "—"}</td></tr>`)
      .join("");

    const mode = s.orientation || "normal";
    const radio = document.querySelector(`input[name="orientation"][value="${mode}"]`);
    if (radio) radio.checked = true;
  }

  document.getElementById("btn-advanced").addEventListener("click", async () => {
    if (busy) return;
    setBusy(true);
    try {
      const next = !advancedOn;
      await api("/api/advanced", {
        method: "POST",
        body: JSON.stringify({ enabled: next }),
      });
      // Apply flag before UI refresh so Config (REPO_BRANCH) and Quirks stay in sync.
      advancedOn = next;
      applyAdvancedVisibility();
      await refreshSystem();
      await Promise.all([refreshQuirks(), refreshConfig()]);
      if (advancedOn) await refreshChannels();
    } catch (e) {
      setStatus(e.message, "err");
    } finally {
      setBusy(false);
    }
  });

  document.getElementById("btn-update").addEventListener("click", async () => {
    if (busy) return;
    const box = document.getElementById("update-log");
    setBusy(true);
    try {
      const r = await api("/api/update/run", { method: "POST", body: "{}" });
      await followJob(r.job_id, box, () => refreshSystem());
    } catch (e) {
      log(box, e.message);
    } finally {
      setBusy(false);
    }
  });

  document.getElementById("btn-diagnostics").addEventListener("click", async () => {
    if (busy) return;
    const box = document.getElementById("update-log");
    setBusy(true);
    try {
      const r = await api("/api/diagnostics/run", { method: "POST", body: "{}" });
      if (r && r.ok) {
        log(
          box,
          t(
            "Diagnostics opened in a terminal window.",
            "Diagnose in einem Terminalfenster geöffnet."
          )
        );
      } else {
        log(
          box,
          (r && (r.stderr || r.stdout)) ||
            t("Could not start diagnostics.", "Diagnose konnte nicht gestartet werden.")
        );
      }
    } catch (e) {
      log(box, e.message);
    } finally {
      setBusy(false);
    }
  });

  function parseQuirksPayload(data) {
    if (Array.isArray(data.items)) {
      if (typeof data.advanced_mode === "boolean") advancedOn = data.advanced_mode;
      return {
        dev: data.dev_mode ? "1" : "0",
        rows: data.items.map((it) => ({
          id: it.id,
          name: (de && it.name_de) || it.name || it.id,
          summary: (de && it.summary_de) || it.summary || "",
          catalog: it.catalog || "—",
          installed: it.installed || "",
          enabled: it.enabled ? "1" : "0",
          follow: it.follow ? "1" : "0",
          source: it.source || "",
          source_url: it.source_url || "",
          git_branch: it.git_branch || "",
        })),
      };
    }
    return { dev: "0", rows: [] };
  }

  function quirkHasSettings(id) {
    const entry = schemasCache.find((s) => s.id === id);
    if (!entry || !entry.schema) return false;
    const props = entry.schema.properties || {};
    return Object.keys(props).some((k) => k !== "KIOSK_USER" && k !== "UVC" && k !== "DARTS_HUB");
  }

  function quirkIsPresent(row) {
    return Boolean(row.installed) || row.source === "imported" || row.enabled === "1";
  }

  function addRowBtn(td, label, cls, opts) {
    const b = document.createElement("button");
    b.type = "button";
    b.className = "ad-btn ad-btn-sm " + (cls || "");
    b.textContent = label;
    if (opts && opts.disabled) {
      b.disabled = true;
      b.title = opts.title || "";
    } else if (opts && opts.title) {
      b.title = opts.title;
    }
    if (opts && opts.onClick) b.addEventListener("click", opts.onClick);
    td.appendChild(b);
    return b;
  }

  function sortQuirksRows(rows) {
    return rows.slice().sort((a, b) => {
      const ae = a.enabled === "1" ? 0 : 1;
      const be = b.enabled === "1" ? 0 : 1;
      if (ae !== be) return ae - be;
      const ai = quirkIsPresent(a) ? 0 : 1;
      const bi = quirkIsPresent(b) ? 0 : 1;
      if (ai !== bi) return ai - bi;
      return (a.id || "")
        .toLocaleLowerCase()
        .localeCompare((b.id || "").toLocaleLowerCase(), de ? "de" : "en");
    });
  }

  function renderQuirksTable() {
    const q = (document.getElementById("quirk-search").value || "").toLowerCase();
    const tbody = document.querySelector("#quirks-table tbody");
    tbody.innerHTML = "";
    for (const row of sortQuirksRows(quirksCache)) {
      const hay =
        `${row.id} ${row.name} ${row.summary || ""} ${row.source} ${row.git_branch}`.toLowerCase();
      if (q && !hay.includes(q)) continue;
      const tr = document.createElement("tr");
      const enabled = row.enabled === "1";
      const hasSettings = quirkHasSettings(row.id);
      const present = quirkIsPresent(row);
      const branchNote =
        advancedOn && row.git_branch ? ` <span class="ad-muted">(${row.git_branch})</span>` : "";
      const summaryHtml = row.summary
        ? `<div class="ad-muted" style="font-size:0.9em;margin-top:0.2em">${row.summary}</div>`
        : "";
      tr.innerHTML = `
        <td><code>${row.id}</code></td>
        <td>${row.name}${branchNote}${summaryHtml}</td>
        <td>${row.catalog}</td>
        <td>${row.installed || "—"}</td>
        <td><span class="ad-badge ${enabled ? "ad-badge-ok" : "ad-badge-off"}">${
          enabled ? t("yes", "ja") : t("no", "nein")
        }</span></td>
        <td class="ad-row-actions"></td>`;
      const td = tr.lastElementChild;

      if (!enabled) {
        addRowBtn(td, t("Enable", "Aktivieren"), "ad-btn-primary", {
          onClick: async () => {
            if (busy) return;
            const box = document.getElementById("quirks-log");
            setBusy(true);
            try {
              const r = await api("/api/quirks/enable", {
                method: "POST",
                body: JSON.stringify({ id: row.id }),
              });
              await followJob(r.job_id, box, () => refreshQuirks());
            } catch (e) {
              log(box, e.message);
            } finally {
              setBusy(false);
            }
          },
        });
      } else {
        addRowBtn(td, t("Disable", "Deaktivieren"), "", {
          onClick: async () => {
            if (busy) return;
            const box = document.getElementById("quirks-log");
            setBusy(true);
            try {
              const r = await api("/api/quirks/disable", {
                method: "POST",
                body: JSON.stringify({ id: row.id }),
              });
              await followJob(r.job_id, box, () => refreshQuirks());
            } catch (e) {
              log(box, e.message);
            } finally {
              setBusy(false);
            }
          },
        });
      }

      addRowBtn(td, t("Settings", "Einstellungen"), "", {
        disabled: !hasSettings,
        title: hasSettings
          ? ""
          : t("This quirk has no configurable settings.", "Dieses Quirk hat keine Einstellungen."),
        onClick: () => openQuirkConfig(row.id),
      });

      if (advancedOn && row.source === "imported" && row.source_url) {
        addRowBtn(td, t("Branch", "Branch"), "", {
          onClick: async () => {
            if (busy) return;
            const next = prompt(
              t(`Git branch for ${row.id}`, `Git-Branch für ${row.id}`),
              row.git_branch || "main"
            );
            if (next == null) return;
            const branch = next.trim();
            if (!branch) return;
            const box = document.getElementById("quirks-log");
            setBusy(true);
            try {
              const r = await api("/api/quirks/set-branch", {
                method: "POST",
                body: JSON.stringify({ id: row.id, branch }),
              });
              await followJob(r.job_id, box, () => refreshQuirks());
            } catch (e) {
              log(box, e.message);
            } finally {
              setBusy(false);
            }
          },
        });
      }

      addRowBtn(td, t("Remove", "Entfernen"), "ad-btn-danger", {
        disabled: !present,
        title: present
          ? ""
          : t("Not installed on this machine.", "Auf diesem Gerät nicht installiert."),
        onClick: async () => {
          if (busy) return;
          if (!confirm(t(`Remove quirk ${row.id}?`, `Quirk ${row.id} entfernen?`))) return;
          const box = document.getElementById("quirks-log");
          setBusy(true);
          try {
            const r = await api("/api/quirks/remove", {
              method: "POST",
              body: JSON.stringify({ id: row.id }),
            });
            await followJob(r.job_id, box, () => refreshQuirks());
          } catch (e) {
            log(box, e.message);
          } finally {
            setBusy(false);
          }
        },
      });

      tbody.appendChild(tr);
    }
  }

  function setImportOpen(open) {
    const box = document.getElementById("import-box");
    const btn = document.getElementById("btn-import");
    if (!btn) return;
    box.hidden = !open;
    btn.setAttribute("aria-expanded", open ? "true" : "false");
    btn.textContent = open
      ? t("Hide import", "Import ausblenden")
      : t("Import quirk", "Quirk importieren");
  }

  function syncImportBranchVisibility() {
    const kind = document.getElementById("import-kind").value;
    document.getElementById("import-branch-field").hidden = kind !== "git";
  }

  async function refreshQuirks() {
    const data = await api("/api/quirks");
    const parsed = parseQuirksPayload(data || {});
    quirksCache = parsed.rows;
    if (typeof data.advanced_mode === "boolean") {
      advancedOn = data.advanced_mode;
      applyAdvancedVisibility();
    }
    if (!advancedOn) setImportOpen(false);
    if (advancedOn) refreshChannels().catch(() => {});
    renderQuirksTable();
  }

  async function refreshChannels() {
    const data = await api("/api/quirks/channels");
    const sel = document.getElementById("channel-select");
    const refEl = document.getElementById("channel-ref");
    if (!sel) return;
    const channels = Array.isArray(data.channels) ? data.channels : [];
    const active = data.active || "";
    sel.innerHTML = channels
      .map(
        (c) =>
          `<option value="${escapeAttr(c.id)}" ${c.id === active ? "selected" : ""}>${escapeHtml(
            c.name || c.id
          )}</option>`
      )
      .join("");
    if (refEl) {
      const shortRef = (data.quirks_ref || "").slice(0, 12);
      refEl.textContent = shortRef
        ? `QUIRKS_REF ${shortRef}… · ${data.quirks_url || ""}`
        : data.quirks_url || "";
    }
  }

  function escapeHtml(s) {
    return String(s)
      .replace(/&/g, "&amp;")
      .replace(/</g, "&lt;")
      .replace(/>/g, "&gt;")
      .replace(/"/g, "&quot;");
  }
  function escapeAttr(s) {
    return escapeHtml(s).replace(/'/g, "&#39;");
  }

  document.getElementById("quirk-search").addEventListener("input", renderQuirksTable);
  document.getElementById("btn-channel-manage").addEventListener("click", () => {
    const box = document.getElementById("channel-manage");
    setChannelManageOpen(box.hidden);
  });
  document.getElementById("channel-select").addEventListener("change", async () => {
    if (busy || !advancedOn) return;
    const id = document.getElementById("channel-select").value;
    if (!id) return;
    if (
      !confirm(
        t("Switch quirks channel and sync catalog?", "Quirks-Kanal wechseln und Katalog syncen?")
      )
    ) {
      await refreshChannels();
      return;
    }
    const box = document.getElementById("quirks-log");
    setBusy(true);
    try {
      const r = await api("/api/quirks/channel-use", {
        method: "POST",
        body: JSON.stringify({ id }),
      });
      await followJob(r.job_id, box, () => Promise.all([refreshQuirks(), refreshChannels()]));
    } catch (e) {
      log(box, e.message);
      await refreshChannels();
    } finally {
      setBusy(false);
    }
  });
  document.getElementById("btn-channel-add").addEventListener("click", async () => {
    if (busy || !advancedOn) return;
    const id = document.getElementById("channel-new-id").value.trim();
    const name = document.getElementById("channel-new-name").value.trim() || id;
    const url = document.getElementById("channel-new-url").value.trim();
    const box = document.getElementById("quirks-log");
    if (!id || !url) {
      log(box, t("Need id and git URL.", "Id und Git-URL nötig."));
      return;
    }
    setBusy(true);
    try {
      await api("/api/quirks/channel-add", {
        method: "POST",
        body: JSON.stringify({ id, name, url }),
      });
      document.getElementById("channel-new-id").value = "";
      document.getElementById("channel-new-name").value = "";
      document.getElementById("channel-new-url").value = "";
      await refreshChannels();
    } catch (e) {
      log(box, e.message);
    } finally {
      setBusy(false);
    }
  });
  document.getElementById("btn-channel-remove").addEventListener("click", async () => {
    if (busy || !advancedOn) return;
    const id = document.getElementById("channel-select").value;
    const box = document.getElementById("quirks-log");
    if (!id || id === "official") {
      log(box, t("Pick a non-official channel to remove.", "Anderen Kanal als Official wählen."));
      return;
    }
    setBusy(true);
    try {
      await api("/api/quirks/channel-remove", {
        method: "POST",
        body: JSON.stringify({ id }),
      });
      await refreshChannels();
    } catch (e) {
      log(box, e.message);
    } finally {
      setBusy(false);
    }
  });
  document.getElementById("btn-catalog-update").addEventListener("click", async () => {
    if (busy) return;
    const box = document.getElementById("quirks-log");
    const btn = document.getElementById("btn-catalog-update");
    setBusy(true);
    setStatus(t("Updating quirks catalog…", "Quirks-Katalog wird aktualisiert…"), "warn");
    log(box, t("Updating quirks catalog…", "Quirks-Katalog wird aktualisiert…"));
    try {
      const r = await api("/api/quirks/catalog-update", { method: "POST", body: "{}" });
      await followJob(r.job_id, box, async (job) => {
        await Promise.all([refreshQuirks(), advancedOn ? refreshChannels() : Promise.resolve()]);
        if (job && job.ok) {
          setStatus(t("Catalog updated", "Katalog aktualisiert"), "ok");
          log(box, t("Catalog update succeeded.", "Katalog-Update erfolgreich."));
          if (btn) {
            const prev = btn.textContent;
            btn.textContent = t("Catalog updated", "Katalog aktualisiert");
            setTimeout(() => {
              btn.textContent = prev;
            }, 2500);
          }
        } else {
          const code = job && job.code != null ? ` (exit ${job.code})` : "";
          setStatus(
            t(`Catalog update failed${code}`, `Katalog-Update fehlgeschlagen${code}`),
            "err"
          );
          log(box, t(`Catalog update failed${code}`, `Katalog-Update fehlgeschlagen${code}`));
        }
      });
    } catch (e) {
      setStatus(e.message || t("Catalog update failed", "Katalog-Update fehlgeschlagen"), "err");
      log(box, e.message);
    } finally {
      setBusy(false);
    }
  });
  document.getElementById("btn-quirks-update").addEventListener("click", async () => {
    if (busy) return;
    const box = document.getElementById("quirks-log");
    setBusy(true);
    try {
      const r = await api("/api/quirks/update", { method: "POST", body: "{}" });
      await followJob(r.job_id, box, () => refreshQuirks());
    } catch (e) {
      log(box, e.message);
    } finally {
      setBusy(false);
    }
  });
  document.getElementById("btn-import").addEventListener("click", () => {
    const box = document.getElementById("import-box");
    setImportOpen(box.hidden);
    syncImportBranchVisibility();
  });
  document.getElementById("import-kind").addEventListener("change", syncImportBranchVisibility);
  document.getElementById("btn-import-run").addEventListener("click", async () => {
    if (busy || !advancedOn) return;
    const kind = document.getElementById("import-kind").value;
    const src = document.getElementById("import-src").value.trim();
    const branch = document.getElementById("import-branch").value.trim();
    const box = document.getElementById("quirks-log");
    if (!src) {
      log(box, t("Enter a URL or zip path first.", "Zuerst URL oder Zip-Pfad eingeben."));
      return;
    }
    setBusy(true);
    try {
      const body = { kind, src };
      if (kind === "git" && branch) body.branch = branch;
      const r = await api("/api/quirks/import", { method: "POST", body: JSON.stringify(body) });
      await followJob(r.job_id, box, () => refreshQuirks());
      setImportOpen(false);
    } catch (e) {
      log(box, e.message);
    } finally {
      setBusy(false);
    }
  });

  function fieldTitle(prop, key) {
    if (de && prop.title_de) return prop.title_de;
    return prop.title || key;
  }
  function fieldHint(prop) {
    if (de && prop.description_de) return prop.description_de;
    return prop.description || "";
  }

  function renderSchemaForm(container, schema, values, prefix) {
    container.innerHTML = "";
    const props = (schema && schema.properties) || {};
    const skip = new Set(["KIOSK_USER", "UVC", "DARTS_HUB"]);
    // Repo branch is advanced-only (test installs). Never show it in normal mode.
    if (prefix === "core" && advancedOn !== true) skip.add("REPO_BRANCH");
    const keys = Object.keys(props).filter((k) => !skip.has(k));
    if (!keys.length) {
      container.innerHTML = `<p class="lead">${t("No configurable fields.", "Keine konfigurierbaren Felder.")}</p>`;
      return;
    }
    for (const key of keys) {
      const prop = props[key];
      const wrap = document.createElement("div");
      wrap.className = "ad-field";
      const id = `${prefix}-${key}`;
      const label = document.createElement("label");
      label.htmlFor = id;
      label.textContent = fieldTitle(prop, key);
      let input;
      if (prop.type === "boolean") {
        wrap.className = "ad-check";
        input = document.createElement("input");
        input.type = "checkbox";
        input.id = id;
        input.checked = Boolean(values[key]);
        wrap.appendChild(input);
        wrap.appendChild(label);
      } else if (prop.enum) {
        wrap.appendChild(label);
        input = document.createElement("select");
        input.id = id;
        for (const opt of prop.enum) {
          const o = document.createElement("option");
          o.value = opt;
          o.textContent = opt;
          if (String(values[key] ?? prop.default) === String(opt)) o.selected = true;
          input.appendChild(o);
        }
        wrap.appendChild(input);
      } else {
        wrap.appendChild(label);
        input = document.createElement("input");
        input.type = "text";
        input.id = id;
        input.value =
          values[key] != null
            ? String(values[key])
            : prop.default != null
              ? String(prop.default)
              : "";
        if (key === "REPO_BRANCH")
          input.placeholder = (lastSystem && lastSystem.repo_branch_active) || "main";
        wrap.appendChild(input);
      }
      input.dataset.key = key;
      const hint = fieldHint(prop);
      if (hint && prop.type !== "boolean") {
        const p = document.createElement("div");
        p.className = "hint";
        p.textContent = hint;
        wrap.appendChild(p);
      }
      container.appendChild(wrap);
    }
  }

  function readForm(container) {
    const out = {};
    container.querySelectorAll("[data-key]").forEach((el) => {
      out[el.dataset.key] = el.type === "checkbox" ? el.checked : el.value;
    });
    return out;
  }

  async function refreshConfig() {
    const [cfg, schemas] = await Promise.all([api("/api/config"), api("/api/schemas")]);
    schemasCache = schemas.schemas || [];
    const coreSchema = schemasCache.find((s) => s.id === "core");
    if (coreSchema)
      renderSchemaForm(
        document.getElementById("config-form"),
        coreSchema.schema,
        cfg.core || {},
        "core"
      );
    if (activeQuirkConfig && quirkHasSettings(activeQuirkConfig)) {
      await openQuirkConfig(activeQuirkConfig);
    } else {
      activeQuirkConfig = null;
      document.getElementById("quirk-config-panel").hidden = true;
      document.getElementById("quirk-config-form").dataset.quirk = "";
    }
  }

  async function openQuirkConfig(qid) {
    if (!quirkHasSettings(qid)) return;
    activeQuirkConfig = qid;
    showTab("config");
    const panel = document.getElementById("quirk-config-panel");
    const heading = document.getElementById("quirk-config-heading");
    const form = document.getElementById("quirk-config-form");
    const schema = schemasCache.find((s) => s.id === qid);
    heading.textContent = t(`Quirk: ${qid}`, `Quirk: ${qid}`);
    const cfg = await api("/api/config");
    const values = (cfg.quirks && cfg.quirks[qid]) || {};
    renderSchemaForm(form, schema.schema, values, "quirk-" + qid);
    form.dataset.quirk = qid;
    panel.hidden = false;
  }

  document.getElementById("btn-config-save").addEventListener("click", async () => {
    if (busy) return;
    const box = document.getElementById("config-log");
    setBusy(true);
    try {
      const core = readForm(document.getElementById("config-form"));
      const existing = await api("/api/config/core");
      // Preserve REPO_BRANCH when advanced is off (field hidden).
      if (!advancedOn && existing.REPO_BRANCH != null && core.REPO_BRANCH == null) {
        core.REPO_BRANCH = existing.REPO_BRANCH;
      }
      await api("/api/config/core", {
        method: "PUT",
        body: JSON.stringify(Object.assign({}, existing, core)),
      });
      const qform = document.getElementById("quirk-config-form");
      if (qform.dataset.quirk) {
        await api("/api/config/quirks/" + encodeURIComponent(qform.dataset.quirk), {
          method: "PUT",
          body: JSON.stringify(readForm(qform)),
        });
      }
      log(box, t("Saved.", "Gespeichert."));
      await Promise.all([refreshConfig(), refreshSystem()]);
    } catch (e) {
      log(box, e.message);
    } finally {
      setBusy(false);
    }
  });

  document.getElementById("btn-config-export").addEventListener("click", async () => {
    if (busy) return;
    const box = document.getElementById("config-log");
    setBusy(true);
    try {
      const r = await api("/api/config/export", {
        method: "POST",
        body: "{}",
      });
      const path = (r && r.path) || "~/Tools/export/autodarts-settings-….json";
      log(box, t(`Exported to ${path}`, `Exportiert nach ${path}`));
    } catch (e) {
      log(box, e.message);
    } finally {
      setBusy(false);
    }
  });

  document.getElementById("btn-config-import").addEventListener("click", () => {
    document.getElementById("config-import-file").click();
  });
  document.getElementById("config-import-file").addEventListener("change", async (ev) => {
    const file = ev.target.files && ev.target.files[0];
    ev.target.value = "";
    if (!file) return;
    const box = document.getElementById("config-log");
    setBusy(true);
    try {
      const text = await file.text();
      const payload = JSON.parse(text);
      const result = await api("/api/config/import", {
        method: "POST",
        body: JSON.stringify(payload),
      });
      const nCfg = (result.quirks_imported || []).length;
      const en = result.enabled_quirks || null;
      let msg = t(
        `Imported settings (${nCfg} quirk configs).`,
        `Einstellungen importiert (${nCfg} Quirk-Konfigs).`
      );
      if (en) {
        const nEn = (en.enabled || []).length;
        const nDis = (en.disabled || []).length;
        const nErr = (en.errors || []).length;
        msg +=
          " " +
          t(
            `Active quirks: ${nEn} on, ${nDis} off` + (nErr ? `, ${nErr} failed` : "") + ".",
            `Aktive Quirks: ${nEn} an, ${nDis} aus` + (nErr ? `, ${nErr} fehlgeschlagen` : "") + "."
          );
      }
      log(box, msg);
      await Promise.all([refreshConfig(), refreshSystem(), refreshQuirks()]);
    } catch (e) {
      log(box, e.message);
    } finally {
      setBusy(false);
    }
  });

  async function applyOrientation(orientation, opts = {}) {
    const silent = Boolean(opts.silent);
    const box = document.getElementById("display-log");
    if (busy) return;
    setBusy(true);
    try {
      const r = await api("/api/display", {
        method: "POST",
        body: JSON.stringify({ orientation }),
      });
      if (r.ok) {
        if (!silent) log(box, t("Applied.", "Übernommen."));
      } else {
        log(
          box,
          r.stderr || r.stdout || t("Display change failed.", "Bildschirmänderung fehlgeschlagen.")
        );
      }
      await refreshSystem();
    } catch (e) {
      log(box, e.message);
    } finally {
      setBusy(false);
    }
  }

  document.querySelectorAll('input[name="orientation"]').forEach((input) => {
    input.addEventListener("change", () => {
      if (!input.checked) return;
      applyOrientation(input.value);
    });
  });

  async function boot() {
    try {
      await refreshSystem();
      await Promise.all([refreshConfig(), refreshQuirks()]);
      if (advancedOn) await refreshChannels();
      setStatus(t("Connected (localhost)", "Verbunden (localhost)"), "ok");
    } catch (e) {
      setStatus(e.message, "err");
    }
  }

  boot();
})();
