import { defineConfig } from 'vitepress'

// HMG-API's website: docs/ in the repo, published to GitHub Pages by
// .github/workflows/pages.yml. Visual style and logo by zpoon.
// mods/community.md is made at build time from catalog/ (tools/catalog.py site);
// the old GitHub wiki pages point here (tools/wiki-stubs.py).
const repo = 'https://github.com/Open-HMG/HMG-API'

export default defineConfig({
  title: 'HMG-API',
  description: 'The mod manager for Hyundai, Kia and Genesis Gen5W navigation head units',
  base: '/HMG-API/',
  lang: 'en',
  cleanUrls: true,
  lastUpdated: true,
  // missing page links fail the build; tools/check-anchors.py checks #fragment anchors
  ignoreDeadLinks: false,
  markdown: {
    anchor: {
      // Match GitHub heading slugs (strip punctuation instead of replacing with '-')
      // so relative #anchor links work identically on GitHub and on VitePress.
      slugify: (s) =>
        s
          .trim()
          .toLowerCase()
          .replace(/[^\p{L}\p{N}\s-]/gu, '')
          .replace(/\s+/g, '-'),
    },
  },
  head: [
    ['link', { rel: 'icon', type: 'image/png', href: '/HMG-API/logo.png' }],
    ['meta', { name: 'theme-color', content: '#41ae47' }],
  ],

  themeConfig: {
    logo: '/logo.png',
    search: { provider: 'local' },
    outline: 'deep',

    nav: [
      { text: '2.0 Release', link: '/release-2-0/' },
      { text: 'User Guide', link: '/guide/install', activeMatch: '/guide/(?!support|vs-nemesis)' },
      {
        text: 'Mods',
        items: [
          { text: 'Browse Mod Catalog', link: '/mods/catalog' },
          { text: 'Full Catalog Index (SHA-256)', link: '/mods/community' },
          { text: 'Core & Official Mods Overview', link: '/mods/' },
          { text: 'Wireless CarPlay + Android Auto', link: '/mods/wireless-carplay-aa' },
          { text: 'EV Routing (Android Auto & CarPlay)', link: '/mods/projection-ev-routing' },
          { text: 'Phone Turn-by-Turn (Cluster & HUD)', link: '/mods/projection-tbt' },
          { text: 'Car Sound (EQ, Speed & Bose Amp)', link: '/mods/car-sound' },
          { text: 'ADB, adbd & CarPlay Identity', link: '/mods/adb' },
        ],
      },
      { text: 'vs NEMESIS', link: '/guide/vs-nemesis' },
      {
        text: 'Developers',
        items: [
          { text: 'Developing for HMG-API', link: '/dev/' },
          { text: 'Using the Mod SDK', link: '/dev/sdk' },
          { text: 'Getting Into the Catalog', link: '/dev/catalog-submission' },
          { text: 'mod.json Reference', link: '/mod-reference' },
          { text: 'Settings & Driver Profiles', link: '/settings' },
          { text: 'Hook Points', link: '/hook-points' },
          { text: 'Vehicle Commands', link: '/vehicle-commands' },
        ],
      },
      { text: 'Contributing', link: '/contributing/' },
      { text: 'Support', link: '/guide/support' },
    ],

    sidebar: [
      {
        text: 'HMG-API 2.0',
        items: [
          { text: "What's New in 2.0", link: '/release-2-0/' },
          { text: 'HMG-API 2.0 vs NEMESIS', link: '/guide/vs-nemesis' },
        ],
      },
      {
        text: 'User Guide',
        items: [
          { text: 'Supported cars', link: '/guide/supported-cars' },
          { text: 'Installing HMG-API', link: '/guide/install' },
          { text: 'Installing with Engineering Mode', link: '/guide/install-engineering-mode' },
          { text: 'Installing and removing mods', link: '/guide/mods' },
          { text: 'Using the HMG-API app', link: '/guide/app' },
          { text: 'What mods can add', link: '/guide/what-mods-can-add' },
          { text: 'When two mods want the same thing', link: '/guide/mod-conflicts' },
          { text: 'What HMG-API never does', link: '/guide/never-does' },
          { text: 'Updating head unit software', link: '/guide/updating-head-unit' },
          { text: 'Uninstalling', link: '/guide/uninstall' },
        ],
      },
      {
        text: 'Help & Diagnostics',
        items: [
          { text: 'Troubleshooting', link: '/guide/troubleshooting' },
          { text: 'Car Report', link: '/guide/car-report' },
          { text: 'Getting help', link: '/guide/getting-help' },
        ],
      },
      {
        text: 'Mods & Catalog',
        items: [
          { text: 'Browse Mod Catalog', link: '/mods/catalog' },
          { text: 'Full Catalog Index (SHA-256)', link: '/mods/community' },
          { text: 'Core & Official Mods', link: '/mods/' },
          { text: 'Wireless CarPlay + Android Auto', link: '/mods/wireless-carplay-aa' },
          { text: 'EV Routing (Android Auto & CarPlay)', link: '/mods/projection-ev-routing' },
          { text: 'Phone Turn-by-Turn', link: '/mods/projection-tbt' },
          { text: 'Car Sound', link: '/mods/car-sound' },
          { text: 'ADB, adbd & CarPlay Identity', link: '/mods/adb' },
        ],
      },
      {
        text: 'Developers',
        items: [
          { text: 'Developing for HMG-API', link: '/dev/' },
          { text: 'Using the Mod SDK', link: '/dev/sdk' },
          { text: 'Getting Into the Catalog', link: '/dev/catalog-submission' },
          { text: 'Making mods (quick guide)', link: '/guide/making-mods' },
          { text: 'mod.json reference', link: '/mod-reference' },
          { text: 'Settings', link: '/settings' },
          { text: 'Mods in their own repositories', link: '/mod-repos' },
          { text: 'Hook points', link: '/hook-points' },
          { text: 'Hook point naming', link: '/hook-naming' },
          { text: 'Vehicle commands', link: '/vehicle-commands' },
          { text: 'Home Wi-Fi & ap2 mode', link: '/wifi-ap2' },
        ],
      },
      {
        text: 'Community & Maintainers',
        collapsed: true,
        items: [
          { text: 'Contributing to HMG-API', link: '/contributing/' },
          { text: 'Maintainers & Support', link: '/guide/support' },
          { text: 'Releasing', link: '/releasing' },
          { text: 'Car trees', link: '/car-trees' },
          { text: 'Car test session', link: '/car-test' },
          { text: 'MICOM map', link: '/micom-map' },
          { text: 'What community mods need', link: '/api-plan' },
          { text: 'Research: base map', link: '/research/base-map' },
          { text: 'Research: radio base state', link: '/research/radio-base-state' },
        ],
      },
    ],

    socialLinks: [{ icon: 'github', link: repo }],

    editLink: {
      pattern: `${repo}/edit/main/docs/:path`,
      text: 'Edit this page on GitHub',
    },

    footer: {
      message: 'HMG-API is free, made by volunteers (AGPL-3.0). Visual style & logo by zpoon.',
      copyright: 'Not affiliated with Hyundai, Kia, or Genesis.',
    },
  },
})
