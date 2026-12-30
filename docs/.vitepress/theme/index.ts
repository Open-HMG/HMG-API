import DefaultTheme from 'vitepress/theme'
import type { Theme } from 'vitepress'
import CatalogExplorer from './components/CatalogExplorer.vue'
import SupportedCarsTable from './components/SupportedCarsTable.vue'
import './custom.css'

export default {
  extends: DefaultTheme,
  enhanceApp({ app }) {
    app.component('CatalogExplorer', CatalogExplorer)
    app.component('SupportedCarsTable', SupportedCarsTable)
  },
} satisfies Theme
