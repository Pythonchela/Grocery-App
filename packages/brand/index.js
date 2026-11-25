/**
 * packages/brand — brand identity, keyed by brand id.
 *
 * The previous lib/brandConfig.js was a single frozen object, so "spin up a
 * second app with different branding" meant editing the file the first app
 * depends on. Making this a map is the whole difference: a new storefront,
 * a seller portal or a white-label tenant registers an entry here and every
 * component in packages/ui and packages/commerce-ui renders it unchanged.
 *
 * Colour does NOT live here — that is packages/tokens. This file is names,
 * words, legal text and destinations only.
 */

/** Fields every brand must supply. Anything omitted falls back to `base`. */
const base = {
  id: 'base',

  // Identity
  name: 'Grozi',
  nameUpper: 'GROZI',
  nameDisplay: 'GRO', // logo text before the accent part
  nameAccent: 'ZI', // rendered in the accent colour
  logoInitials: 'GZ',
  tagline: 'FRESHNESS AT YOUR DOORSTEP',
  editionLabel: "Spring '26 Edition",
  appStoreName: 'Grozi App Store',
  devDomain: 'Grozi.dev',

  // Legal & contact
  legalEntity: 'Grozi',
  domain: 'grocery.46-202-164-8.sslip.io', // the temporary address; set the real domain when there is one
  supportEmail: 'solutionsintellihive@gmail.com',
  grievanceOfficer: 'Grievance Officer, Grozi',

  // Product surface names
  walletName: 'Grozi Wallet',
  loyaltyName: 'Grozi Points',
  responseLabel: 'Grozi Response', // shown above an admin reply to a review

  // Storage key prefix. Namespaced per brand so two brands served from the same
  // origin can't read each other's session. Kept as it was when the app was renamed, so
  // nobody is signed out and no cart is lost.
  storageNamespace: 'haatvia',

  // Currency & locale
  currency: 'INR',
  currencySymbol: '₹',
  locale: 'en-IN',

  // Footer / legal navigation. Real hrefs — the previous footer rendered these
  // as <span> elements with cursor-pointer and no destination.
  footerLinks: [
    { label: 'Privacy Policy', href: '/legal/privacy' },
    { label: 'Terms of Service', href: '/legal/terms' },
    { label: 'Returns & Refunds', href: '/legal/returns' },
    { label: 'Contact Us', href: '/legal/contact' },
  ],
};

/** Registered brands. Add an entry to launch a differently-branded app. */
const brands = {
  grozi: { ...base, id: 'grozi' },
};

/**
 * Resolve a brand by id, falling back to the default.
 * Set NEXT_PUBLIC_BRAND to switch a deployment without a code change.
 */
export function getBrand(id = process.env.NEXT_PUBLIC_BRAND || 'grozi') {
  return brands[id] || brands.grozi;
}

export const brand = getBrand();

/** SEO metadata derived from whichever brand is active. */
export function getSeo(b = brand) {
  return {
    title: `${b.name} | Grocery, Fruits, Vegetables & Daily Essentials`,
    description:
      'Fresh groceries, fruits, vegetables and daily essentials delivered to your doorstep, with food made to order. Freshness at your doorstep.',
    keywords: `${b.name}, grocery delivery, fruits, vegetables, daily essentials, food delivery, online grocery India`,
    og: {
      title: `${b.name} | Freshness at your doorstep`,
      description: 'Groceries, fruits, vegetables and daily essentials, delivered fresh.',
      url: `https://${b.domain}`,
      siteName: b.name,
      imageAlt: `${b.name}: grocery, fruits, vegetables and daily essentials`,
    },
  };
}

export const seo = getSeo();

/** Namespaced localStorage keys, so brands never collide on a shared origin. */
export function storageKey(name, b = brand) {
  return `${b.storageNamespace}_${name}`;
}

export default brand;
