'use client';

import React, { useState, useEffect } from 'react';
import Link from 'next/link';
import { useRouter } from 'next/navigation';
import {
  Search,
  Mic,
  ShoppingBag,
  Video,
  ChevronDown,
  Menu,
  X,
  Sparkles,
  UserRound,
} from 'lucide-react';
import NotificationBell from './NotificationBell';
import { ThemeToggle } from './ThemeToggle';
import { useStore } from './providers/StoreProvider';
import { apiFetch } from '../lib/apiClient';
import { brand } from '@ds/brand';
import { useBrandLogo } from './providers/BrandProvider';
import { Button } from '@ds/ui';

export default function Navbar({
  cartCount,
  onOpenCart,
  onOpenVoice,
  currentView,
  onToggleView,
}) {
  const { authUser } = useStore();
  // A single-business store has no one to sell for it, so no invitation to.
  const [selectedLang, setSelectedLang] = useState('English');
  const [selectedStore, setSelectedStore] = useState('Bengaluru HSR Store');
  const [showStoreMenu, setShowStoreMenu] = useState(false);
  const [showLangMenu, setShowLangMenu] = useState(false);
  const [activeDropdown, setActiveDropdown] = useState(null); // 'products' | 'why' | null
  const [showMobileMenu, setShowMobileMenu] = useState(false);
  const [searchQuery, setSearchQuery] = useState('');
  // Reels are opt-in per product — most stores will have none. Rather than
  // advertise a feature that leads to an empty page, the nav checks once
  // whether anything is actually live and only then shows the links.
  const [hasReels, setHasReels] = useState(false);
  // The real categories, for the menu: the shop is whatever the owner has put in it.
  const [categories, setCategories] = useState([]);
  // How soon, and what to suggest in the search box: both come from the shop's own products.
  const [eta, setEta] = useState(null);
  const [hints, setHints] = useState([]);
  const [hintAt, setHintAt] = useState(0);

  useEffect(() => {
    let alive = true;
    apiFetch('/products?per_page=40')
      .then((res) => {
        if (!alive) return;
        const items = res.data || [];
        const minutes = items
          .map((p) => Number(p.delivery_info?.prep_minutes) || Number(p.prep_minutes) || 0)
          .filter((m) => m > 0)
          .sort((a, b) => a - b);
        if (minutes.length) {
          const [low, high] = [minutes[0], minutes[minutes.length - 1]];
          setEta(low === high ? `${low} min` : `${low}–${high} min`);
        }
        setHints([...new Set(items.map((p) => String(p.title || '').replace(/^Sample: /, '')).filter(Boolean))].slice(0, 5));
      })
      .catch(() => { /* the header just shows no time and a plain hint */ });
    return () => { alive = false; };
  }, []);

  useEffect(() => {
    if (hints.length < 2) return undefined;
    const t = setInterval(() => setHintAt((n) => n + 1), 3000);
    return () => clearInterval(t);
  }, [hints.length]);

  useEffect(() => {
    let alive = true;
    apiFetch('/categories')
      .then((res) => { if (alive) setCategories(res.data || []); })
      .catch(() => { /* the menu just stays short */ });
    return () => { alive = false; };
  }, []);

  useEffect(() => {
    let alive = true;
    apiFetch('/reels?per_page=1')
      .then((res) => {
        if (alive) setHasReels((res.meta?.total ?? 0) > 0);
      })
      .catch(() => {
        // A failed check just keeps the links hidden — reels are optional, so
        // this must never surface as a navbar error.
      });
    return () => {
      alive = false;
    };
  }, []);
  const router = useRouter();
  const logoUrl = useBrandLogo();

  const handleSearch = (e) => {
    e.preventDefault();
    if (searchQuery.trim()) {
      router.push(`/search?q=${encodeURIComponent(searchQuery.trim())}`);
    }
  };

  const stores = ['Bengaluru HSR Store', 'Mumbai Bandra Store', 'Delhi CP Store', 'Kolkata Park St Store', 'Hyderabad Jubilee Store'];
  const languages = ['English', 'हिंदी (Hindi)', 'தமிழ் (Tamil)', 'తెలుగు (Telugu)', 'Hinglish'];

  return (
    <header className="sticky top-0 z-50 bg-surface text-ink border-b border-line font-sans shadow-subtle">
      

      {/* The header, drawn the way quick-delivery sites draw theirs: logo, how soon, a wide search box, login and cart. */}
      <div className="max-w-7xl mx-auto px-4 sm:px-6 lg:px-8 py-3 flex flex-wrap items-center gap-x-3 gap-y-2 sm:flex-nowrap sm:gap-5">
        {/* Brand logo */}
        <Link href="/" className="flex shrink-0 items-center gap-2 group">
          {logoUrl ? (
            <img src={logoUrl} alt="" className="w-10 h-10 object-contain" />
          ) : (
            <div className="w-10 h-10 rounded-card bg-inverse p-0.5 shadow-subtle">
              <div className="w-full h-full bg-surface rounded-[14px] flex items-center justify-center font-black text-ink text-xl tracking-wider">
                {brand.logoInitials.charAt(0)}<span className="text-danger">{brand.logoInitials.charAt(1)}</span>
              </div>
            </div>
          )}
          <span className="hidden sm:block font-black text-2xl tracking-tight text-ink">
            {brand.nameDisplay}<span className="text-danger">{brand.nameAccent}</span>
          </span>
        </Link>

        {/* How soon, and the way into the categories */}
        <div className="hidden lg:block shrink-0 border-l border-line pl-5">
          <p className="text-sm font-black leading-tight text-ink">Delivery in {eta || 'minutes'}</p>
          <button
            type="button"
            onClick={() => setActiveDropdown(activeDropdown === 'products' ? null : 'products')}
            aria-expanded={activeDropdown === 'products'}
            className="mt-0.5 flex items-center gap-1 text-xs font-semibold text-ink-muted hover:text-ink"
          >
            Browse categories
            <ChevronDown className={`w-3.5 h-3.5 transition-transform ${activeDropdown === 'products' ? 'rotate-180' : ''}`} />
          </button>
        </div>

        {/* A wide search box whose hint walks through the shop's own products */}
        <form onSubmit={handleSearch} role="search" className="relative order-last w-full min-w-0 sm:order-none sm:w-auto sm:flex-1 sm:max-w-2xl">
          <label htmlFor="navbar-search" className="sr-only">Search the catalogue</label>
          <Search className="pointer-events-none absolute left-3.5 top-1/2 h-4 w-4 -translate-y-1/2 text-ink-muted" />
          <input
            id="navbar-search"
            type="search"
            placeholder={hints.length ? `Search "${hints[hintAt % hints.length]}"` : 'Search for products'}
            value={searchQuery}
            onChange={(e) => setSearchQuery(e.target.value)}
            className="h-11 w-full rounded-control border border-line bg-surface-sunken pl-10 pr-11 text-sm font-medium text-ink placeholder-ink-subtle transition focus:border-line-strong focus:bg-surface focus:outline-none"
          />
          <button
            type="button"
            onClick={onOpenVoice}
            title="Voice search"
            aria-label="Voice search"
            className="absolute right-2 top-1/2 flex h-7 w-7 -translate-y-1/2 items-center justify-center rounded-pill text-ink-muted transition hover:bg-line hover:text-ink"
          >
            <Mic className="w-4 h-4" />
          </button>
        </form>

        <div className="ml-auto flex shrink-0 items-center gap-2 sm:gap-4">
          {hasReels && (
            <Link href="/reels" className="hidden xl:flex items-center gap-1 text-sm font-bold text-ink-muted hover:text-ink">
              <Video className="w-4 h-4 text-accent" /> Reels
            </Link>
          )}

          <ThemeToggle />

          <NotificationBell />

          <Link
            href="/account/orders"
            className="hidden sm:flex items-center gap-1.5 text-sm font-bold text-ink hover:text-accent"
          >
            <UserRound className="w-4 h-4" />
            {authUser ? (authUser.name?.split(' ')[0] || 'Account') : 'Login'}
          </Link>

          <Button
            size="sm"
            onClick={onOpenCart}
            leadingIcon={<ShoppingBag className="w-4 h-4" />}
          >
            <span>My Cart</span>
            {cartCount > 0 && (
              <span className="bg-surface text-accent font-black text-[11px] min-w-5 h-5 px-1 rounded-pill flex items-center justify-center">
                {cartCount}
              </span>
            )}
          </Button>

          {/* Mobile menu trigger */}
          <button
            onClick={() => setShowMobileMenu(!showMobileMenu)}
            aria-label="Menu"
            className="lg:hidden p-1.5 text-ink-muted hover:text-ink"
          >
            {showMobileMenu ? <X className="w-6 h-6" /> : <Menu className="w-6 h-6" />}
          </button>
        </div>
      </div>

      {/* Categories: the real ones, each with its picture */}
      {activeDropdown === 'products' && (
        <div
          className="absolute left-0 top-full w-full bg-surface border-y border-line shadow-panel z-50 text-ink"
          onMouseLeave={() => setActiveDropdown(null)}
        >
          <div className="max-w-7xl mx-auto px-4 sm:px-6 lg:px-8 py-6">
            <ul className="grid grid-cols-2 gap-3 sm:grid-cols-3 lg:grid-cols-5">
              {categories.map((c) => (
                <li key={c.id}>
                  <Link href={`/category/${c.slug}`} onClick={() => setActiveDropdown(null)} className="flex items-center gap-3 rounded-card p-2 text-sm font-bold text-ink hover:bg-surface-sunken">
                    <span className="flex h-12 w-12 shrink-0 items-center justify-center overflow-hidden rounded-pill bg-surface-sunken">
                      {c.cover_image_url || c.image_url ? <img src={c.cover_image_url || c.image_url} alt="" className="h-full w-full object-cover" loading="lazy" /> : <Sparkles className="h-5 w-5 text-accent" />}
                    </span>
                    {c.name}
                  </Link>
                </li>
              ))}
            </ul>
          </div>
        </div>
      )}
      {/* MOBILE MENU */}
      {showMobileMenu && (
        <div className="lg:hidden bg-surface border-b border-line p-4 space-y-3">
          {categories.map((c) => (
            <Link key={c.id} href={`/category/${c.slug}`} onClick={() => setShowMobileMenu(false)} className="block py-2 text-sm font-bold text-ink">
              {c.name}
            </Link>
          ))}
          <Link href="/search" onClick={() => setShowMobileMenu(false)} className="block py-2 text-sm font-bold text-ink">
            All items
          </Link>
          {hasReels && (
            <Link href="/reels" onClick={() => setShowMobileMenu(false)} className="block py-2 text-sm font-bold text-accent">
              Reels
            </Link>
          )}
          <Link href="/account/orders" onClick={() => setShowMobileMenu(false)} className="block py-2 text-sm font-bold text-ink">
            My Orders
          </Link>
        </div>
      )}

    </header>
  );
}
