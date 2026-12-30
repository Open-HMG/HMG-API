<script setup lang="ts">
import { computed, ref } from 'vue'
import { data } from '../data/catalog.data'

const search = ref('')
const selectedCategory = ref('All')
const onlyOfficial = ref(false)

const categories = computed(() => {
  const set = new Set<string>(['All'])
  for (const m of data.mods) set.add(m.category)
  return Array.from(set)
})

const filteredMods = computed(() => {
  const q = search.value.trim().toLowerCase()
  return data.mods.filter((mod) => {
    if (selectedCategory.value !== 'All' && mod.category !== selectedCategory.value) return false
    if (onlyOfficial.value && !mod.officialOrg) return false
    if (!q) return true
    return (
      mod.name.toLowerCase().includes(q) ||
      mod.id.toLowerCase().includes(q) ||
      mod.description.toLowerCase().includes(q) ||
      mod.authors.join(' ').toLowerCase().includes(q) ||
      mod.scopeLabel.toLowerCase().includes(q)
    )
  })
})
</script>

<template>
  <div class="catalog-explorer">
    <div class="catalog-stats">
      <div class="stat-box">
        <span class="stat-value">{{ data.mods.length }}</span>
        <span class="stat-label">Listed Catalog Mods</span>
      </div>
      <div class="stat-box">
        <span class="stat-value">{{ data.authorsCount }}</span>
        <span class="stat-label">Trusted Author Keys</span>
      </div>
      <div class="stat-box">
        <span class="stat-value">Hourly</span>
        <span class="stat-label">Auto-Update Sync</span>
      </div>
      <div class="stat-box">
        <span class="stat-value">SHA-256 + Sig</span>
        <span class="stat-label">Verified Packages</span>
      </div>
    </div>

    <div class="catalog-controls">
      <input
        v-model="search"
        type="search"
        class="catalog-search"
        placeholder="Search mods by name, feature, author, or car (e.g. CarPlay, EV, seat, button, 12V)..."
        aria-label="Search mods"
      />
      <label class="official-toggle">
        <input v-model="onlyOfficial" type="checkbox" />
        <span>Open-HMG org only</span>
      </label>
    </div>

    <div class="category-pills" role="tablist" aria-label="Mod categories">
      <button
        v-for="cat in categories"
        :key="cat"
        type="button"
        class="cat-pill"
        :class="{ active: selectedCategory === cat }"
        @click="selectedCategory = cat"
      >
        {{ cat }}
      </button>
    </div>

    <p class="result-count">
      Showing <strong>{{ filteredMods.length }}</strong> of {{ data.mods.length }} catalog mods (synced directly from
      <code>catalog/*.json</code>).
    </p>

    <div v-if="filteredMods.length === 0" class="empty-state">
      No mods match "{{ search }}". Try clearing your search or switching category.
    </div>

    <div class="mod-grid">
      <article v-for="mod in filteredMods" :key="mod.id" class="mod-card">
        <header class="mod-header">
          <div>
            <h3 class="mod-title">{{ mod.name }}</h3>
            <div class="mod-id-row">
              <code class="mod-id">{{ mod.id }}</code>
              <span class="mod-version">v{{ mod.version }}</span>
            </div>
          </div>
          <div class="mod-badges">
            <span v-if="mod.officialOrg" class="status-pill green">Open-HMG</span>
            <span v-else-if="mod.trustedAuthor" class="status-pill neutral">Trusted Author</span>
          </div>
        </header>

        <p class="mod-desc">{{ mod.description }}</p>

        <dl class="mod-meta">
          <div>
            <dt>Author</dt>
            <dd>{{ mod.authors.join(', ') }}</dd>
          </div>
          <div>
            <dt>Compatibility</dt>
            <dd>{{ mod.scopeLabel }}</dd>
          </div>
          <div>
            <dt>Requires HMG-API</dt>
            <dd><code>{{ mod.hmgapi || '>=1.0.0' }}</code></dd>
          </div>
          <div>
            <dt>License</dt>
            <dd>{{ mod.license }}</dd>
          </div>
        </dl>

        <footer class="mod-actions">
          <a :href="mod.repo" target="_blank" rel="noopener noreferrer" class="btn-secondary">
            GitHub Repo ↗
          </a>
          <a :href="mod.download" target="_blank" rel="noopener noreferrer" class="btn-primary">
            Download .zip
          </a>
        </footer>
      </article>
    </div>

    <section class="upcoming-section">
      <h2>In Development &amp; Pre-Release Ecosystem Mods</h2>
      <p class="upcoming-intro">
        The main catalog only lists final releases (no <code>-alpha</code>/<code>-beta</code>/<code>-rc</code> builds).
        These companion mods are actively developed across Open-HMG and community repositories and can be installed from
        their GitHub releases via USB stick (<code>HMGAPI/updates/</code>) while in beta or awaiting catalog listing.
      </p>
      <div class="mod-grid">
        <article v-for="mod in data.upcoming" :key="mod.id" class="mod-card upcoming-card">
          <header class="mod-header">
            <div>
              <h3 class="mod-title">{{ mod.name }}</h3>
              <div class="mod-id-row">
                <code class="mod-id">{{ mod.id }}</code>
                <span class="status-pill warn">{{ mod.status }}</span>
              </div>
            </div>
          </header>
          <p class="mod-desc">{{ mod.description }}</p>
          <p class="mod-note">{{ mod.notes }}</p>
          <footer class="mod-actions">
            <a :href="mod.repo" target="_blank" rel="noopener noreferrer" class="btn-secondary">
              View Repository &amp; Releases ↗
            </a>
          </footer>
        </article>
      </div>
    </section>
  </div>
</template>

<style scoped>
.catalog-explorer {
  margin-top: 1.25rem;
}

.catalog-stats {
  display: grid;
  grid-template-columns: repeat(auto-fit, minmax(150px, 1fr));
  gap: 0.75rem;
  margin-bottom: 1.5rem;
}

.stat-box {
  background: var(--hmg-panel);
  border: 1px solid var(--hmg-border);
  border-radius: 12px;
  padding: 0.9rem 1rem;
  display: flex;
  flex-direction: column;
  gap: 0.2rem;
}

.stat-value {
  font-size: 1.35rem;
  font-weight: 700;
  color: var(--vp-c-brand-1);
}

.stat-label {
  font-size: 0.8rem;
  color: var(--vp-c-text-2);
}

.catalog-controls {
  display: flex;
  flex-wrap: wrap;
  gap: 0.75rem;
  align-items: center;
  margin-bottom: 0.9rem;
}

.catalog-search {
  flex: 1 1 320px;
  padding: 0.65rem 0.9rem;
  border-radius: 10px;
  border: 1px solid var(--hmg-border);
  background: var(--hmg-panel);
  color: var(--vp-c-text-1);
  font-size: 0.95rem;
}

.catalog-search:focus {
  outline: none;
  border-color: var(--vp-c-brand-1);
}

.official-toggle {
  display: inline-flex;
  align-items: center;
  gap: 0.45rem;
  font-size: 0.9rem;
  color: var(--vp-c-text-2);
  cursor: pointer;
  user-select: none;
}

.category-pills {
  display: flex;
  flex-wrap: wrap;
  gap: 0.5rem;
  margin-bottom: 1rem;
}

.cat-pill {
  padding: 0.35rem 0.8rem;
  border-radius: 999px;
  border: 1px solid var(--hmg-border);
  background: var(--hmg-panel);
  color: var(--vp-c-text-2);
  font-size: 0.84rem;
  font-weight: 500;
  cursor: pointer;
  transition: all 0.15s ease;
}

.cat-pill:hover {
  border-color: var(--vp-c-brand-1);
  color: var(--vp-c-text-1);
}

.cat-pill.active {
  background: var(--vp-c-brand-2);
  border-color: var(--vp-c-brand-2);
  color: #0a140c;
  font-weight: 600;
}

.result-count {
  font-size: 0.88rem;
  color: var(--vp-c-text-2);
  margin: 0 0 1rem;
}

.empty-state {
  padding: 2rem;
  text-align: center;
  background: var(--hmg-panel);
  border: 1px dashed var(--hmg-border);
  border-radius: 12px;
  color: var(--vp-c-text-2);
}

.mod-grid {
  display: grid;
  grid-template-columns: repeat(auto-fill, minmax(310px, 1fr));
  gap: 1rem;
}

.mod-card {
  background: var(--hmg-panel);
  border: 1px solid var(--hmg-border);
  border-radius: 14px;
  padding: 1.15rem;
  display: flex;
  flex-direction: column;
  gap: 0.75rem;
  transition: border-color 0.15s ease, transform 0.15s ease;
}

.mod-card:hover {
  border-color: var(--vp-c-brand-1);
  transform: translateY(-1px);
}

.mod-header {
  display: flex;
  justify-content: space-between;
  align-items: flex-start;
  gap: 0.6rem;
}

.mod-title {
  margin: 0 !important;
  font-size: 1.08rem !important;
  line-height: 1.3 !important;
  border: none !important;
  padding: 0 !important;
}

.mod-id-row {
  display: flex;
  flex-wrap: wrap;
  align-items: center;
  gap: 0.45rem;
  margin-top: 0.35rem;
}

.mod-id {
  font-size: 0.76rem;
}

.mod-version {
  font-size: 0.78rem;
  font-weight: 600;
  color: var(--vp-c-text-2);
}

.mod-badges {
  flex-shrink: 0;
}

.mod-desc {
  margin: 0 !important;
  font-size: 0.9rem;
  line-height: 1.5;
  color: var(--vp-c-text-2);
  flex: 1;
}

.mod-note {
  margin: 0 !important;
  font-size: 0.82rem;
  padding: 0.55rem 0.7rem;
  border-radius: 8px;
  background: var(--hmg-panel-2);
  border: 1px solid var(--hmg-border);
  color: var(--vp-c-text-2);
}

.mod-meta {
  display: grid;
  grid-template-columns: 1fr 1fr;
  gap: 0.55rem 0.8rem;
  margin: 0;
  padding-top: 0.65rem;
  border-top: 1px solid var(--hmg-border);
  font-size: 0.82rem;
}

.mod-meta dt {
  color: var(--vp-c-text-3);
  font-size: 0.73rem;
  text-transform: uppercase;
  letter-spacing: 0.03em;
}

.mod-meta dd {
  margin: 0.1rem 0 0;
  color: var(--vp-c-text-1);
  font-weight: 500;
}

.mod-actions {
  display: flex;
  gap: 0.55rem;
  margin-top: 0.25rem;
}

.btn-primary,
.btn-secondary {
  flex: 1;
  text-align: center;
  padding: 0.48rem 0.75rem;
  border-radius: 8px;
  font-size: 0.85rem;
  font-weight: 600;
  text-decoration: none !important;
  transition: opacity 0.15s ease, border-color 0.15s ease;
}

.btn-primary {
  background: var(--vp-c-brand-2);
  color: #0a140c !important;
}

.btn-primary:hover {
  opacity: 0.9;
}

.btn-secondary {
  background: var(--hmg-panel-2);
  border: 1px solid var(--hmg-border);
  color: var(--vp-c-text-1) !important;
}

.btn-secondary:hover {
  border-color: var(--vp-c-brand-1);
}

.upcoming-section {
  margin-top: 2.5rem;
}

.upcoming-intro {
  color: var(--vp-c-text-2);
  margin-bottom: 1.25rem;
}

.upcoming-card {
  border-style: dashed;
}
</style>
