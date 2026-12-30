import fs from 'node:fs'
import path from 'node:path'

export interface CatalogMod {
  id: string
  name: string
  description: string
  authors: string[]
  license: string
  uuid: string
  version: string
  repo: string
  download: string
  sha256: string
  hmgapi?: string
  system?: unknown
  requires?: unknown[]
  conflicts?: unknown[]
  replaces?: unknown[]
  wifi?: { hotspot?: boolean }
  category: string
  scopeLabel: string
  trustedAuthor: boolean
  officialOrg: boolean
}

export interface UpcomingMod {
  id: string
  name: string
  description: string
  authors: string[]
  license: string
  status: string
  repo: string
  category: string
  notes: string
}

export interface CatalogData {
  mods: CatalogMod[]
  upcoming: UpcomingMod[]
  authorsCount: number
  generatedAt: string
}

function classifyMod(id: string, name: string, description: string): string {
  const text = `${id} ${name} ${description}`.toLowerCase()
  if (text.includes('carplay') || text.includes('android auto') || text.includes('ev routing') || text.includes('turn-by-turn')) {
    return 'Phone Projection & EV'
  }
  if (text.includes('battery') || text.includes('kilowatch') || text.includes('charging')) {
    return 'EV & Battery'
  }
  if (text.includes('seat') || text.includes('comfort') || text.includes('sound') || text.includes('volume')) {
    return 'Comfort & Audio'
  }
  if (text.includes('button') || text.includes('tile') || text.includes('split screen')) {
    return 'UI & Controls'
  }
  return 'Connectivity & Tools'
}

function describeScope(system: unknown): string {
  if (!system) return 'All Gen5W cars'
  if (Array.isArray(system)) {
    const regions = new Set<string>()
    for (const entry of system) {
      if (entry && typeof entry === 'object' && 'region' in entry) {
        const reg = (entry as { region?: string | string[] }).region
        if (Array.isArray(reg)) reg.forEach((r) => regions.add(r))
        else if (typeof reg === 'string') regions.add(reg)
      }
    }
    if (regions.size > 0) {
      return `Mapped cars (${Array.from(regions).sort().join(', ')})`
    }
    return 'Specific car builds'
  }
  if (typeof system === 'object' && system !== null) {
    const obj = system as { model?: string[]; platform?: string[] }
    if (obj.model && obj.model.length > 0) {
      const hasOnlyEgmp = obj.model.every((m) => ['NEEV', 'NEEV23', 'NEEV23SE', 'CEEV', 'CVEV'].includes(m))
      if (hasOnlyEgmp) return 'E-GMP EVs (Ioniq 5, Ioniq 6, EV6)'
      return `${obj.model.length} EV models (E-GMP + Hyundai/Kia EVs)`
    }
    if (obj.platform && obj.platform.length > 0) {
      return `Platform: ${obj.platform.join(', ')}`
    }
  }
  return 'All Gen5W cars'
}

declare const data: CatalogData
export { data }

export default {
  watch: ['../../../../catalog/*.json', '../../../../maps/authors.json'],
  load(): CatalogData {
    const repoRoot = path.resolve(__dirname, '../../../..')
    const catalogDir = path.join(repoRoot, 'catalog')
    const authorsPath = path.join(repoRoot, 'maps', 'authors.json')

    let trustedUuids = new Set<string>()
    if (fs.existsSync(authorsPath)) {
      const authorsJson = JSON.parse(fs.readFileSync(authorsPath, 'utf-8'))
      if (authorsJson?.authors) {
        trustedUuids = new Set(Object.keys(authorsJson.authors))
      }
    }

    const mods: CatalogMod[] = []
    if (fs.existsSync(catalogDir)) {
      const files = fs.readdirSync(catalogDir)
        .filter((f) => f.endsWith('.json') && f !== 'index.json' && f !== 'withdrawn.json')
        .sort()
      for (const file of files) {
        const raw = JSON.parse(fs.readFileSync(path.join(catalogDir, file), 'utf-8'))
        const repo: string = raw.repo || ''
        mods.push({
          ...raw,
          category: classifyMod(raw.id, raw.name, raw.description),
          scopeLabel: describeScope(raw.system),
          trustedAuthor: trustedUuids.has(raw.uuid),
          officialOrg: repo.toLowerCase().includes('github.com/open-hmg/'),
        })
      }
    }

    const upcoming: UpcomingMod[] = [
      {
        id: 'projection-tbt',
        name: 'Phone Turn-by-Turn (CarPlay + Android Auto)',
        description:
          'Standalone turn-by-turn directions on the instrument cluster and HUD (including AR HUD arrows & distance bar) for wired or wireless CarPlay and Android Auto. Split out of Wireless CarPlay + Android Auto 3.0 so wired-only cars can install it independently.',
        authors: ['Open-HMG', 'AwsomeFox', 'VysseCodes'],
        license: 'AGPL-3.0',
        status: 'v1.0.0-beta.2 · Pre-release',
        repo: 'https://github.com/Open-HMG/projection-tbt',
        category: 'Phone Projection & EV',
        notes: 'Pairs with Wireless CarPlay + Android Auto 3.0+ for wireless, or works standalone for wired phones.',
      },
      {
        id: 'car-sound',
        name: 'Car Sound',
        description:
          '5-band equalizer, bass boost, speed-sensitive volume/bass/treble curves, low-volume loudness lift, and clip guard across all Android audio — using the car’s own amplifier controls on Bose systems for real boosts.',
        authors: ['AwsomeFox'],
        license: 'AGPL-3.0',
        status: 'v1.0.0 · Catalog PR pending',
        repo: 'https://github.com/AwsomeFox/hmgapi-car-sound',
        category: 'Comfort & Audio',
        notes: 'Tuned on a 2024 Ioniq 5 Limited (Bose); works in Android-alone mode on other Gen5W amplifiers.',
      },
      {
        id: 'projection-ev-routing-combined',
        name: 'EV Routing for Android Auto & CarPlay (Combined)',
        description:
          'Next major update (v0.9.0-beta.1 / v1.0) bringing both Android Auto Google Maps and Apple Maps EV routing together in one mod with learned road load and DC charge curve calibration.',
        authors: ['willemcvu', 'AwsomeFox'],
        license: 'AGPL-3.0',
        status: 'v0.9.0-beta.1 · Pre-release',
        repo: 'https://github.com/Open-HMG/projection-ev-routing',
        category: 'Phone Projection & EV',
        notes: 'Ships as an update to the listed egmp-aa-ev catalog entry once final.',
      },
    ]

    return {
      mods,
      upcoming,
      authorsCount: trustedUuids.size,
      generatedAt: new Date().toISOString().slice(0, 10),
    }
  },
}
