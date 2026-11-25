'use client';

import React, { useEffect, useState } from 'react';
import Link from 'next/link';
import { ChevronLeft, ChevronRight, Clock, Minus, Plus, Star, Tag } from 'lucide-react';
import ProductCard from '../../ProductCard';
import DietMark from '../../DietMark';
import { useStore } from '../../providers/StoreProvider';
import { hasRequiredOptions } from '../../../lib/productOptions';

/**
 * The food and grocery store's home page, laid out the way quick-delivery apps lay theirs out: a
 * banner that swipes, a few picture cards for the aisles, every category as a tile, then a rail of
 * products for each aisle with ADD on every item. Dishes get big picture cards, the way
 * food-ordering apps show them. Nothing here is a made-up promise: the time is the range of the
 * preparation times the products declare, and "up to N% off" is the best real discount in stock.
 */

const prepOf = (p) => Number(p.deliveryInfo?.prep_minutes) || Number(p.prepMinutes) || 0;
const money = (n) => `₹${Number(n).toLocaleString('en-IN')}`;
const clean = (title) => title.replace(/^Sample: /, '');

export function readyRange(products) {
  const minutes = products.map(prepOf).filter((m) => m > 0).sort((a, b) => a - b);
  if (!minutes.length) return null;
  const [low, high] = [minutes[0], minutes[minutes.length - 1]];
  return low === high ? `${low} min` : `${low}–${high} min`;
}

/** True when most of a category's goods are dishes, so they are shown as dish cards. */
// Fruit and milk carry a veg mark too, but they are ready in minutes, so they stay on the shelf.
const looksLikeFood = (items) => items.length > 0 && items.filter((p) => p.diet && prepOf(p) >= 15).length * 2 >= items.length;

const catImage = (c) => c.coverImageUrl || c.imageUrl || null;

/** The big banner: slides that change by themselves, with arrows and dots. */
function Banner({ slides }) {
  const [i, setI] = useState(0);
  const [paused, setPaused] = useState(false);

  useEffect(() => {
    if (slides.length < 2 || paused) return undefined;
    const t = setInterval(() => setI((n) => (n + 1) % slides.length), 5000);
    return () => clearInterval(t);
  }, [slides.length, paused]);

  if (!slides.length) return null;
  const go = (n) => setI((n + slides.length) % slides.length);

  return (
    <div className="relative" onMouseEnter={() => setPaused(true)} onMouseLeave={() => setPaused(false)}>
      <div className="overflow-hidden rounded-[24px]">
        <div className="flex transition-transform duration-500 ease-out" style={{ transform: `translateX(-${i * 100}%)` }}>
          {slides.map((s, n) => (
            <Link
              key={s.key}
              href={s.href}
              aria-hidden={n !== i}
              tabIndex={n === i ? 0 : -1}
              className={`relative block h-44 w-full shrink-0 overflow-hidden bg-gradient-to-r sm:h-60 lg:h-72 ${s.tone}`}
            >
              {s.image && (
                <img
                  src={s.image}
                  alt=""
                  className="absolute inset-y-0 right-0 h-full w-3/5 object-cover [mask-image:linear-gradient(to_right,transparent,black_45%)] sm:w-1/2"
                />
              )}
              <div className="relative flex h-full max-w-[62%] flex-col justify-center gap-2 p-5 text-white sm:max-w-[55%] sm:gap-3 sm:p-10">
                <h2 className="text-2xl font-black leading-tight sm:text-4xl lg:text-5xl">{s.title}</h2>
                <p className="text-sm font-medium text-white/85 sm:text-lg">{s.subtitle}</p>
                <span className="mt-1 inline-flex w-fit items-center rounded-control bg-highlight px-4 py-2 text-sm font-black text-on-highlight sm:px-6 sm:py-3 sm:text-base">
                  {s.button}
                </span>
              </div>
              {s.badge && (
                <span className="absolute right-3 top-3 rounded-control bg-highlight px-3 py-1.5 text-xs font-black text-on-highlight sm:right-6 sm:top-6 sm:text-sm">
                  {s.badge}
                </span>
              )}
            </Link>
          ))}
        </div>
      </div>
      {slides.length > 1 && (
        <>
          <button type="button" aria-label="Previous banner" onClick={() => go(i - 1)} className="absolute left-3 top-1/2 hidden h-9 w-9 -translate-y-1/2 items-center justify-center rounded-pill bg-surface/90 text-ink shadow-card hover:bg-surface sm:flex">
            <ChevronLeft className="h-5 w-5" />
          </button>
          <button type="button" aria-label="Next banner" onClick={() => go(i + 1)} className="absolute right-3 top-1/2 hidden h-9 w-9 -translate-y-1/2 items-center justify-center rounded-pill bg-surface/90 text-ink shadow-card hover:bg-surface sm:flex">
            <ChevronRight className="h-5 w-5" />
          </button>
          <div className="mt-3 flex justify-center gap-1.5">
            {slides.map((s, n) => (
              <button key={s.key} type="button" aria-label={`Banner ${n + 1}`} onClick={() => setI(n)} className={`h-1.5 rounded-pill transition-all ${n === i ? 'w-5 bg-accent' : 'w-1.5 bg-line-strong'}`} />
            ))}
          </div>
        </>
      )}
    </div>
  );
}

/** Up to three picture cards under the banner, one for each aisle that has a picture. */
function PromoCards({ categories }) {
  const cards = categories.filter((c) => catImage(c)).slice(0, 3);
  if (!cards.length) return null;
  const tones = ['from-amber-900/85', 'from-violet-900/85', 'from-emerald-900/85'];
  return (
    <div className="-mx-4 flex snap-x gap-3 overflow-x-auto px-4 sm:mx-0 sm:grid sm:grid-cols-3 sm:overflow-visible sm:px-0">
      {cards.map((c, n) => (
        <Link key={c.id} href={`/category/${c.slug}`} className="group relative block h-28 w-64 shrink-0 snap-start overflow-hidden rounded-[20px] sm:h-32 sm:w-auto">
          <img src={catImage(c)} alt="" loading="lazy" className="absolute inset-0 h-full w-full object-cover transition duration-500 group-hover:scale-105" />
          <div className={`absolute inset-0 bg-gradient-to-r ${tones[n % tones.length]} via-black/20 to-transparent`} />
          <div className="relative flex h-full flex-col justify-center gap-0.5 p-5 text-white">
            <span className="text-lg font-black leading-tight sm:text-xl">{c.name}</span>
            <span className="inline-flex items-center text-xs font-bold text-white/90">Order now <ChevronRight className="h-3.5 w-3.5" /></span>
          </div>
        </Link>
      ))}
    </div>
  );
}

const TINTS = ['bg-pastel-green', 'bg-pastel-tan', 'bg-pastel-blue'];

/** "Shop by category": every aisle as a soft rounded tile with its picture. */
function CategoryTiles({ categories }) {
  if (!categories.length) return null;
  return (
    <section aria-label="Shop by category">
      <h2 className="mb-3 text-xl font-black text-ink">Shop by category</h2>
      <div className="grid grid-cols-4 gap-x-3 gap-y-4 sm:grid-cols-6 md:grid-cols-8 lg:grid-cols-10">
        {categories.map((c, n) => (
          <Link key={c.id} href={`/category/${c.slug}`} className="group flex flex-col items-center gap-2 text-center">
            <span className={`block aspect-square w-full overflow-hidden rounded-[20px] p-1.5 transition group-hover:shadow-card ${TINTS[n % TINTS.length]}`}>
              {catImage(c) ? (
                <img src={catImage(c)} alt="" loading="lazy" className="h-full w-full rounded-[15px] object-cover" />
              ) : (
                <span className="flex h-full items-center justify-center text-2xl font-black text-accent">{c.name.slice(0, 1)}</span>
              )}
            </span>
            <span className="text-xs font-bold leading-tight text-ink">{c.name}</span>
          </Link>
        ))}
      </div>
    </section>
  );
}

function Heading({ title, subtitle, href }) {
  return (
    <div className="mb-3 flex items-end justify-between gap-3">
      <div>
        <h2 className="text-xl font-black text-ink">{title}</h2>
        {subtitle && <p className="text-xs font-medium text-ink-muted">{subtitle}</p>}
      </div>
      {href && (
        <Link href={href} className="inline-flex items-center text-sm font-black text-accent hover:underline">
          See all <ChevronRight className="h-4 w-4" />
        </Link>
      )}
    </div>
  );
}

/** A heading, then a row of product cards that scrolls sideways. */
function Rail({ title, subtitle, href, products, onAddToCart }) {
  if (!products.length) return null;
  return (
    <section>
      <Heading title={title} subtitle={subtitle} href={href} />
      <div className="-mx-4 flex snap-x gap-3 overflow-x-auto px-4 pb-6 sm:mx-0 sm:px-0">
        {products.map((p) => (
          <div key={p.id} className="w-40 shrink-0 snap-start sm:w-44 lg:w-48">
            <ProductCard product={p} onAddToCart={onAddToCart} />
          </div>
        ))}
      </div>
    </section>
  );
}

/** One dish as a big picture card: the price on the picture, then the name, the rating and the time. */
function DishCard({ product: p, onAddToCart }) {
  const { handleAddToCart, handleUpdateQty, cartItems } = useStore();
  const add = onAddToCart || handleAddToCart;
  const inStock = p.inStock !== false;
  const variants = p.variants || [];
  const needsChoice = variants.length > 1 || hasRequiredOptions(p.optionGroups || []);
  const lines = cartItems.filter((l) => l.id === p.id);
  const inCart = lines.reduce((n, l) => n + l.quantity, 0);
  const last = lines[lines.length - 1];
  const href = `/product/${p.id}`;
  const prep = prepOf(p);

  const onAdd = (e) => {
    e.preventDefault();
    if (needsChoice) { window.location.assign(href); return; }
    add(p, variants[0] || null);
  };

  return (
    <div className="group w-64 shrink-0 snap-start sm:w-72">
      <div className="relative aspect-[4/3] overflow-hidden rounded-[22px] bg-surface-sunken">
        <Link href={href} className="block h-full w-full">
          <img src={p.image} alt={p.title} loading="lazy" className={`h-full w-full object-cover transition duration-500 group-hover:scale-105 ${inStock ? '' : 'grayscale'}`} />
          <span className="absolute inset-x-0 bottom-0 h-1/2 bg-gradient-to-t from-black/75 to-transparent" />
          <span className="absolute bottom-3 left-4 flex items-baseline gap-1.5 text-white">
            <span className="text-xl font-black">{money(p.price)}</span>
            {p.mrp > p.price && <span className="text-xs font-medium text-white/70 line-through">{money(p.mrp)}</span>}
          </span>
        </Link>
        {p.discount > 0 && inStock && (
          <span className="absolute left-0 top-3 rounded-r-chip bg-accent px-2 py-0.5 text-2xs font-black text-on-accent">{p.discount}% OFF</span>
        )}
        {inStock && (
          <div className="absolute bottom-3 right-3">
            {inCart === 0 ? (
              <button type="button" onClick={onAdd} className="rounded-control border border-accent bg-surface px-5 py-1.5 text-sm font-black text-accent shadow-card transition hover:bg-accent-soft">
                ADD
                {needsChoice && <span className="block text-2xs font-semibold leading-none text-ink-subtle">options</span>}
              </button>
            ) : (
              <div className="flex items-center overflow-hidden rounded-control bg-accent text-on-accent shadow-card">
                <button type="button" aria-label="Remove one" onClick={() => handleUpdateQty(last.cartItemId, last.quantity - 1)} className="p-2 hover:bg-accent-hover"><Minus className="h-3.5 w-3.5" /></button>
                <span className="min-w-6 text-center text-sm font-black">{inCart}</span>
                <button type="button" aria-label="Add one more" onClick={() => (needsChoice ? window.location.assign(href) : handleUpdateQty(last.cartItemId, last.quantity + 1))} className="p-2 hover:bg-accent-hover"><Plus className="h-3.5 w-3.5" /></button>
              </div>
            )}
          </div>
        )}
      </div>
      <Link href={href} className="mt-2 block">
        <span className="flex items-center gap-1.5 text-base font-black text-ink">
          <DietMark diet={p.diet} size="sm" />
          <span className="truncate">{clean(p.title)}</span>
        </span>
        <span className="mt-0.5 flex items-center gap-1.5 text-sm font-bold text-ink">
          {p.rating > 0 && (
            <>
              <span className="flex h-[18px] w-[18px] items-center justify-center rounded-pill bg-success text-ink-inverse"><Star className="h-3 w-3 fill-current" /></span>
              {Number(p.rating).toFixed(1)}
              <span className="text-ink-muted">•</span>
            </>
          )}
          {prep > 0 && (<><Clock className="h-3.5 w-3.5" />{prep}–{prep + 5} mins</>)}
        </span>
        {p.brand && <span className="block truncate text-xs font-medium text-ink-muted">{p.brand}</span>}
      </Link>
    </div>
  );
}

function DishRail({ title, subtitle, href, products, onAddToCart }) {
  if (!products.length) return null;
  return (
    <section>
      <Heading title={title} subtitle={subtitle} href={href} />
      <div className="-mx-4 flex snap-x gap-4 overflow-x-auto px-4 pb-4 sm:mx-0 sm:px-0">
        {products.map((p) => <DishCard key={p.id} product={p} onAddToCart={onAddToCart} />)}
      </div>
    </section>
  );
}

export default function QuickHome({ categories, products, popular, onAddToCart }) {
  const [vegOnly, setVegOnly] = useState(false);
  const [offersOnly, setOffersOnly] = useState(false);

  const keep = (p) => !(vegOnly && (p.diet === 'non_veg' || p.diet === 'egg')) && !(offersOnly && !(p.discount > 0));
  const shown = products.filter(keep);
  const ready = readyRange(products);

  // Banner slides: what is on offer first, then one for each aisle with a picture.
  const deals = shown.filter((p) => p.discount >= 10 && p.inStock !== false).sort((a, b) => b.discount - a.discount);
  const slides = [
    {
      key: 'offers',
      href: '/search',
      tone: 'from-green-900 via-green-700 to-green-500',
      title: deals.length ? 'Great prices, every day' : 'Fresh, fast and at your door',
      subtitle: ready ? `Delivered in ${ready}` : 'Order now and track it live',
      button: 'Order now',
      badge: deals.length ? `Up to ${deals[0].discount}% off` : null,
      image: (deals.length ? deals : shown).find((p) => p.image)?.image || null,
    },
    ...categories.filter((c) => catImage(c)).slice(0, 3).map((c, n) => ({
      key: `cat-${c.id}`,
      href: `/category/${c.slug}`,
      tone: n % 2 === 0 ? 'from-amber-950 via-amber-800 to-amber-600' : 'from-violet-950 via-violet-800 to-violet-600',
      title: c.name,
      subtitle: `Browse everything in ${c.name}`,
      button: 'Explore',
      badge: null,
      image: catImage(c),
    })),
  ];

  const chip = (on) =>
    `inline-flex items-center gap-2 rounded-pill border px-4 py-1.5 text-sm font-bold transition ${
      on ? 'border-accent bg-accent-soft text-accent' : 'border-line bg-surface text-ink-muted hover:border-line-strong'
    }`;

  const seen = new Set();
  const topPicks = [...(popular || []), ...products].filter((p) => (seen.has(p.id) ? false : seen.add(p.id))).filter(keep).slice(0, 12);

  return (
    <div className="space-y-8">
      <Banner slides={slides} />
      <PromoCards categories={categories} />

      <div className="flex flex-wrap gap-2">
        <button type="button" aria-pressed={vegOnly} onClick={() => setVegOnly((v) => !v)} className={chip(vegOnly)}>
          <DietMark diet="veg" /> Veg only
        </button>
        <button type="button" aria-pressed={offersOnly} onClick={() => setOffersOnly((v) => !v)} className={chip(offersOnly)}>
          <Tag className="h-4 w-4" /> Offers
        </button>
      </div>

      <CategoryTiles categories={categories} />

      <Rail title="Bestsellers" subtitle="What shoppers keep coming back for" products={topPicks} onAddToCart={onAddToCart} />

      {categories.map((c) => {
        const items = shown.filter((p) => p.categoryId === c.id).slice(0, 12);
        return looksLikeFood(items) ? (
          <DishRail key={c.id} title={c.name} subtitle="Hot and fresh, made to order" href={`/category/${c.slug}`} products={items} onAddToCart={onAddToCart} />
        ) : (
          <Rail key={c.id} title={c.name} href={`/category/${c.slug}`} products={items} onAddToCart={onAddToCart} />
        );
      })}

      {!shown.length && <p className="py-10 text-center text-sm font-medium text-ink-subtle">Nothing matches those filters right now.</p>}
    </div>
  );
}
