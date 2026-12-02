import { defineConfig } from 'vitepress'

// HMG-API's website: docs/ in the repo, published to GitHub Pages by
// .github/workflows/pages.yml. mods/community.md is made at build time from
// catalog/ (tools/catalog.py site); the old GitHub wiki pages point here
// (tools/wiki-stubs.py).
const repo = 'https://github.com/Open-HMG/HMG-API'

export default defineConfig({
  title: 'HMG-API',
  description: 'A mod manager for Hyundai, Kia and Genesis Gen5W navigation head units',
  base: '/HMG-API/',
  lang: 'en',
  cleanUrls: true,
  lastUpdated: true,
  // pages that link to a missing page or anchor fail the build
  ignoreDeadLinks: false,
  head: [['link', { rel: 'icon', type: 'image/png', href: '/HMG-API/logo.png' }]],

  themeConfig: {
    logo: '/logo.png',
    search: { provider: 'local' },
    outline: 'deep',

    nav: [
      { text: 'Guide', link: '/guide/install', activeMatch: '/guide/' },
      { text: 'Community mods', link: '/mods/community' },
      { text: 'Develop', link: '/mod-reference', activeMatch: '^/(mod-reference|mod-repos|hook-points|vehicle-commands)' },
      { text: 'Downloads', link: `${repo}/releases` },
      { text: 'Support', link: '/guide/support' },
    ],

    sidebar: [
      {
        text: 'Getting started',
        items: [
          { text: 'Supported cars', link: '/guide/supported-cars' },
          { text: 'Installing HMG-API', link: '/guide/install' },
          { text: 'Installing and removing mods', link: '/guide/mods' },
          { text: 'Using the HMG-API app', link: '/guide/app' },
          { text: 'Uninstalling', link: '/guide/uninstall' },
        ],
      },
      {
        text: 'Help',
        items: [
          { text: 'Troubleshooting', link: '/guide/troubleshooting' },
          { text: 'Car Report', link: '/guide/car-report' },
          { text: 'Getting help', link: '/guide/getting-help' },
        ],
      },
      {
        text: 'Mods',
        items: [
          { text: 'Community mods', link: '/mods/community' },
          { text: 'What mods can add', link: '/guide/what-mods-can-add' },
          { text: 'When two mods want the same thing', link: '/guide/mod-conflicts' },
          { text: 'What HMG-API never does', link: '/guide/never-does' },
        ],
      },
      {
        text: 'Developers',
        items: [
          { text: 'Making mods', link: '/guide/making-mods' },
          { text: 'mod.json reference', link: '/mod-reference' },
          { text: 'Mods in their own repositories', link: '/mod-repos' },
          { text: 'Hook points', link: '/hook-points' },
          { text: 'Vehicle commands', link: '/vehicle-commands' },
        ],
      },
      {
        text: 'Maintainers',
        collapsed: true,
        items: [
          { text: 'Releasing', link: '/releasing' },
          { text: 'Car trees', link: '/car-trees' },
          { text: 'Car test session', link: '/car-test' },
          { text: 'MICOM map', link: '/micom-map' },
          { text: 'What community mods need', link: '/api-plan' },
          { text: 'Research: base map', link: '/research/base-map' },
        ],
      },
      { text: 'Supporting HMG-API', link: '/guide/support' },
    ],

    socialLinks: [{ icon: 'github', link: repo }],

    editLink: {
      pattern: `${repo}/edit/main/docs/:path`,
      text: 'Edit this page on GitHub',
    },

    footer: {
      message: 'HMG-API is free, made by volunteers. AGPL-3.0.',
    },
  },
})
