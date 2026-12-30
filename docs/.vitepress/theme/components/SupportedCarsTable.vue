<script setup lang="ts">
import { computed, ref } from 'vue'

interface CarRow {
  region: string
  car: string
  newest: string
  older?: string
  verified?: boolean
  notes?: string
}

const rows: CarRow[] = [
  // USA and Canada
  { region: 'USA & Canada', car: 'Hyundai Ioniq 5 (all trims)', newest: '260903', older: 'USA 260507; Canada 260206', verified: true },
  { region: 'USA & Canada', car: 'Hyundai Ioniq 6', newest: '260903', older: 'USA 260507; 260206', verified: true },
  { region: 'USA & Canada', car: 'Kia EV6', newest: '260903', older: 'USA 260507 ✅; Canada 260206', verified: true },
  { region: 'USA & Canada', car: 'Hyundai Elantra 2024 facelift (and Hybrid, N)', newest: '260903', older: 'USA 260507 (Elantra only)' },
  { region: 'USA & Canada', car: 'Hyundai Elantra (and Hybrid), Sonata (and Hybrid), Santa Fe (and Hybrid, PHEV), Kona, Kona Electric 2020–21, Ioniq (EV/HEV/PHEV), Venue 2020–22, Veloster N, Palisade 2020–22', newest: '260903', older: 'USA 260507; Canada 260206' },
  { region: 'USA & Canada', car: 'Hyundai Tucson (and Hybrid, PHEV), Santa Cruz, Palisade 2023, Kona Electric 2022–23, Kona N, Elantra N (pre-facelift), Venue 2023+', newest: '260903', older: 'USA 260507 (Palisade only)' },
  { region: 'USA & Canada', car: 'Kia K5, Sorento (and Hybrid, PHEV), Stinger, Soul (and EV), Seltos 2021, Niro 2020–22 (EV/HEV/PHEV), Cadenza, Telluride 2020–21', newest: '260903', older: 'USA 260507; Canada 260206' },
  { region: 'USA & Canada', car: 'Kia Sportage (and Hybrid, PHEV), Carnival, Forte, Soul, Seltos 2024, Telluride 2023, Niro 2023 (EV/HEV/PHEV)', newest: '260903', older: 'USA 260507; Canada 260206' },
  { region: 'USA & Canada', car: 'Kia Niro 2025–26 (EV, Hybrid, PHEV)', newest: '261020', older: 'Canada 260206 (EV only)' },
  { region: 'USA & Canada', car: 'Genesis G70', newest: '260903', older: 'USA 260507' },
  { region: 'USA & Canada', car: 'Genesis G70 2025–26', newest: '260903' },

  // Korea
  { region: 'Korea', car: 'Hyundai Ioniq 5', newest: '260902' },
  { region: 'Korea', car: 'Hyundai Ioniq 6', newest: '260902' },
  { region: 'Korea', car: 'Hyundai Avante (and Hybrid), Sonata (and Hybrid), Grandeur (and Hybrid), Santa Fe (and Hybrid), Palisade, Ioniq (EV/HEV/PHEV), Kona (EV/HEV), Veloster N, Venue', newest: '260902' },
  { region: 'Korea', car: 'Hyundai Avante 2023+ (and Hybrid, N), Casper Electric, Porter II', newest: '260902' },
  { region: 'Korea', car: 'Hyundai Tucson (and Hybrid), Palisade, Staria, Casper, Venue, Avante N, Kona N, Porter II EV', newest: '261103', older: '260902' },
  { region: 'Korea', car: 'Kia EV6', newest: '260902', notes: 'Partial map (~2/3 of hook points; made on an owner’s car)' },
  { region: 'Korea', car: 'Kia K5 (and Hybrid), Sorento (and Hybrid), Stinger, Seltos, Soul, Niro (EV/HEV/PHEV), Mohave, K7 (and Hybrid), Morning, Ray', newest: '260902' },
  { region: 'Korea', car: 'Kia K3, K8 (and Hybrid), Carnival, Sportage (and Hybrid), Niro (EV/HEV), Mohave, Seltos, Ray (and EV), Bongo III EV', newest: '260902' },
  { region: 'Korea', car: 'Kia Niro 2025 (EV, Hybrid), Bongo III', newest: '260902' },
  { region: 'Korea', car: 'Genesis G70 & G70 2023', newest: '260902' },

  // India
  { region: 'India', car: 'Hyundai Creta Electric', newest: '260902', older: '260430 ✅', verified: true },
  { region: 'India', car: 'Hyundai Alcazar, Tucson, Verna, Exter, i20 (V102 version)', newest: '260430', notes: 'Same software family as Creta Electric' },
  { region: 'India', car: 'Hyundai Creta, Tucson, Venue, Verna, Exter, i20 (V010 version)', newest: '260430' },
  { region: 'India', car: 'Hyundai Creta 2025, Exter & Verna facelifts', newest: '260430' },
  { region: 'India', car: 'Kia EV6', newest: '260430' },

  // Other regions
  { region: 'Other Regions', car: 'Genesis G70 & G70 2024 (Middle East)', newest: '260326' },
  { region: 'Other Regions', car: 'Genesis G70 (Brazil)', newest: '260415' },
  { region: 'Other Regions', car: 'Hyundai Creta, Kona Electric, Palisade (Brazil)', newest: '260415' },
  { region: 'Other Regions', car: 'Hyundai Inster (Japan)', newest: '260729' },
  { region: 'Other Regions', car: 'Hyundai Ioniq 6 (Singapore)', newest: '260907' },
  { region: 'Other Regions', car: 'Hyundai Stargazer Cartenz X (Indonesia)', newest: '260907' },
]

const search = ref('')
const region = ref('All')
const regions = ['All', 'USA & Canada', 'Korea', 'India', 'Other Regions']

const filtered = computed(() => {
  const q = search.value.trim().toLowerCase()
  return rows.filter((r) => {
    if (region.value !== 'All' && r.region !== region.value) return false
    if (!q) return true
    return (
      r.car.toLowerCase().includes(q) ||
      r.region.toLowerCase().includes(q) ||
      r.newest.toLowerCase().includes(q) ||
      (r.older && r.older.toLowerCase().includes(q))
    )
  })
})
</script>

<template>
  <div class="cars-explorer">
    <div class="cars-controls">
      <input
        v-model="search"
        type="search"
        class="cars-search"
        placeholder="Filter by car model, region, or 6-digit software (e.g. Ioniq 5, EV6, G70, 260903)..."
        aria-label="Filter supported cars"
      />
      <div class="region-pills">
        <button
          v-for="reg in regions"
          :key="reg"
          type="button"
          class="reg-pill"
          :class="{ active: region === reg }"
          @click="region = reg"
        >
          {{ reg }}
        </button>
      </div>
    </div>

    <div class="cars-table-wrap">
      <table>
        <thead>
          <tr>
            <th>Region</th>
            <th>Car Models</th>
            <th>Newest Mapped Software</th>
            <th>Older Mapped Software</th>
            <th>Status</th>
          </tr>
        </thead>
        <tbody>
          <tr v-for="(row, idx) in filtered" :key="idx">
            <td><strong>{{ row.region }}</strong></td>
            <td>
              {{ row.car }}
              <div v-if="row.notes" class="row-note">{{ row.notes }}</div>
            </td>
            <td><code>{{ row.newest }}</code></td>
            <td>{{ row.older || '—' }}</td>
            <td>
              <span v-if="row.verified" class="status-pill green">✅ Checked on a car</span>
              <span v-else class="status-pill neutral">Mapped from stock files</span>
            </td>
          </tr>
        </tbody>
      </table>
    </div>
  </div>
</template>

<style scoped>
.cars-explorer {
  margin: 1.25rem 0;
}

.cars-controls {
  display: flex;
  flex-direction: column;
  gap: 0.75rem;
  margin-bottom: 1rem;
}

.cars-search {
  width: 100%;
  padding: 0.65rem 0.9rem;
  border-radius: 10px;
  border: 1px solid var(--hmg-border);
  background: var(--hmg-panel);
  color: var(--vp-c-text-1);
  font-size: 0.95rem;
}

.cars-search:focus {
  outline: none;
  border-color: var(--vp-c-brand-1);
}

.region-pills {
  display: flex;
  flex-wrap: wrap;
  gap: 0.5rem;
}

.reg-pill {
  padding: 0.35rem 0.8rem;
  border-radius: 999px;
  border: 1px solid var(--hmg-border);
  background: var(--hmg-panel);
  color: var(--vp-c-text-2);
  font-size: 0.84rem;
  font-weight: 500;
  cursor: pointer;
}

.reg-pill.active {
  background: var(--vp-c-brand-2);
  border-color: var(--vp-c-brand-2);
  color: #0a140c;
  font-weight: 600;
}

.cars-table-wrap {
  overflow-x: auto;
}

.row-note {
  font-size: 0.82rem;
  color: var(--vp-c-text-2);
  margin-top: 0.2rem;
}
</style>
