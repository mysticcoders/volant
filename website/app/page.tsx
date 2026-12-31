'use client';
// oxlint-disable next/no-html-link-for-pages -- Plain anchors preserve production navigation; see QUALITY.md.
import Image from 'next/image';
import { useEffect, useState } from 'react';
import { HeroLauncher } from '@/components/hero-launcher';
import { catalogExtensionCount } from '@/lib/catalog';
import { AppearanceButton, useAppearance } from '@/components/site-shell';
import {
  ArrowRight,
  ArrowUpRight,
  Search,
  Calculator,
  Clipboard,
  Target,
  FileText,
  ShieldCheck,
  SlidersHorizontal,
  Check,
} from 'lucide-react';
import {
  Accordion,
  AccordionItem,
  AccordionTrigger,
  AccordionContent,
} from '@/components/ui/accordion';
import {
  SiteFooter,
  SiteHeader,
  downloadURL,
  appVersion,
  repositoryURL,
} from '@/components/site-chrome';
import './home.css';

const questions = [
  [
    'How do I install it, and is it safe?',
    'Yes. Download the macOS disk image, open it, and drag Volant into Applications, or install it with Homebrew: brew install --cask mysticcoders/tap/volant. This is an early release, signed with Developer ID and notarized by Apple. Volant includes Check for Updates in its menu.',
  ],
  [
    'What Mac do I need?',
    'Volant requires macOS 15 or later on a Mac with Apple silicon.',
  ],
  [
    'Where does my data live?',
    'Notes are plain Markdown files on your Mac, or in your own iCloud Drive when you turn on iCloud sync. Clipboard history is encrypted locally with a Keychain key. You choose what to attach to AI prompts; cloud providers receive the messages you send. Updates, optional AI connections, exchange rates and weather use separate helpers. Opt-in iCloud sync carries selected settings and your notes between your Macs and excludes clipboard history and keys.',
  ],
  [
    'Are all the features here in the download?',
    `Yes. Everything on this page is in the current download, Volant ${appVersion}, including the Welcome window, weather from Apple Weather, Focus with app and website blocking, Breaks, the expanded calculator, color themes and theme import, the system commands, and iCloud settings sync.`,
  ],
  [
    'Does it work with Shortcuts?',
    'Yes. You can configure quicklinks to run named Apple Shortcuts, including passing text. You set these up explicitly; Volant doesn’t automatically discover every app’s actions.',
  ],
  [
    'Is Volant open source?',
    'Yes. Volant is open source under the MIT license. You can read the code, report issues, and contribute on GitHub.',
  ],
];

const benefits = [
  {
    id: 'launcher',
    icon: Search,
    title: 'Get there without the detour.',
    text: 'Find apps, files, and contacts. Join your next meeting. Keep the keyboard, lose the hunt.',
    link: '/docs/launcher',
    label: 'Explore the launcher',
  },
  {
    id: 'answers',
    icon: Calculator,
    title: 'An answer. Then back to work.',
    text: 'Calculate, convert units and currencies, or check a time zone right where you search. Type weather for an Apple Weather forecast, here or anywhere.',
    link: '/docs/calculator',
    label: 'Explore the calculator',
  },
  {
    id: 'clipboard',
    icon: Clipboard,
    title: 'Keep the useful bits close.',
    text: 'Find that thing you copied. Jot down a Markdown note. Reuse a snippet instead of typing it again.',
    link: '/docs/clipboard-and-snippets',
    label: 'Explore clipboard & snippets',
  },
  {
    id: 'focus',
    icon: Target,
    title: 'Keep distractions out of reach.',
    text: 'Focus hides distracting apps and blanks blocked sites in Safari, Chrome, Brave and Vivaldi. Breaks reminds you to step away.',
    link: '/docs/focus-and-breaks',
    label: 'Explore Focus & Breaks',
  },
  {
    id: 'notes',
    icon: FileText,
    title: 'Think in Markdown.',
    text: 'Notes that stay ordinary files.',
    link: '/docs/notes',
    label: 'Explore notes',
  },
  {
    id: 'controls',
    icon: SlidersHorizontal,
    title: 'Keep your Mac in reach.',
    text: 'Audio, Wi-Fi, and everyday controls.',
    link: '/docs/system-control',
    label: 'Explore system control',
  },
];

/** What the download is, under each Download button: the version, Apple's notarization and a link
 * to that version's release notes. */
function DownloadFacts() {
  return (
    <p className="home-download-facts">
      Volant {appVersion} · Signed and notarized by Apple ·{' '}
      <a href={`${repositoryURL}/releases/tag/v${appVersion}`}>Release notes</a>
    </p>
  );
}

/** The number of extensions to show: the build-time count first, then the live count this site keeps
 * from the signed catalog (/extensions/count.json, same origin), when it has a fresh one. */
function useExtensionCount() {
  const [count, setCount] = useState<number | null>(catalogExtensionCount);
  useEffect(() => {
    const controller = new AbortController();
    fetch('/extensions/count.json', { signal: controller.signal })
      .then((response) => (response.ok ? response.json() : null))
      .then((body: unknown) => {
        const extensions = (body as { extensions?: unknown } | null)?.extensions;
        if (typeof extensions === 'number' && Number.isInteger(extensions) && extensions > 0) setCount(extensions);
      })
      .catch(() => {});
    return () => controller.abort();
  }, []);
  return count;
}

/** The homepage: the headline, intro and Download above the in-browser launcher card. */
export default function Home() {
  const [appearance, setAppearance] = useAppearance();
  const extensionCount = useExtensionCount();
  return (
    <div className="home-refresh" data-theme={appearance}>
      <a className="skip" href="#main">
        Skip to content
      </a>
      <SiteHeader>
        <AppearanceButton value={appearance} onChange={setAppearance} />
      </SiteHeader>
      <main id="main">
        <section className="home-hero wrap home-hero-try">
          <div className="home-hero-copy">
            <a className="home-announce" href="/iphone">
              Volant for iPhone is in public beta <ArrowRight size={14} />
            </a>
            <h1>
              Your Mac. Your agents.{' '}
              <br />
              <em>One shortcut away.</em>
            </h1>
            <p className="home-intro">
              Launch apps, find what you copied, get quick answers, and reach
              your AI agents. One native Mac launcher. One shortcut to keep
              moving.
            </p>
            <div className="home-actions">
              <a className="button" href={downloadURL} download>
                Download for Mac <ArrowRight size={18} />
              </a>
              <a className="home-secondary" href="/try">
                Try it now <ArrowRight size={16} />
              </a>
            </div>
            <p className="home-requirements">
              Free & open source · macOS 15+ · Apple silicon
            </p>
            <DownloadFacts />
          </div>
          <HeroLauncher />
        </section>
        <div className="home-proof wrap">
          <span>
            <Check size={15} /> No network in the main app
          </span>
          <span>
            <Check size={15} /> No Volant account
          </span>
          <span>
            <Check size={15} /> No telemetry
          </span>
          <a href={repositoryURL}>
            Open source. MIT licensed. <ArrowUpRight size={14} />
          </a>
        </div>
        <section
          className="home-benefits wrap"
          id="features"
          aria-labelledby="benefits-title"
        >
          <div className="home-section-heading">
            <h2 id="benefits-title">Stay with what you’re doing.</h2>
          </div>
          <div className="home-benefit-grid">
            {benefits.map(({ id, icon: Icon, title, text, link, label }) => (
              <article id={id} key={id}>
                <Icon size={24} aria-hidden="true" />
                <h3>{title}</h3>
                <p>{text}</p>
                <a href={link}>
                  {label} <ArrowRight size={15} />
                </a>
              </article>
            ))}
          </div>
        </section>
        <section
          className="home-agents wrap"
          id="agents"
          aria-labelledby="agents-title"
        >
          <div>
            <h2 id="agents-title">
              Your agents need you.{' '}
              <br />
              <em>Skip the tab hunt.</em>
            </h2>
            <p>
              See which Claude Code and Codex sessions are waiting on you,
              answer supported questions, and start an AI conversation without
              leaving your flow.
            </p>
            <a href="/docs/agents">
              Meet your agent workspace <ArrowRight size={16} />
            </a>
            <p className="home-fineprint">
              Works with sessions in Rex and Herdr. Cloud chat uses your chosen
              provider; local model servers are supported too.
            </p>
          </div>
          <figure>
            <a
              href="/images/agent-attention-dark.png"
              aria-label="View the full-size native agent question"
            >
              <Image
                unoptimized
                src="/images/agent-attention-dark.png"
                alt="Native Volant showing a fictional Codex question waiting for a decision."
                width={1500}
                height={960}
              />
            </a>
            <figcaption>
              Native development capture · fictional question
            </figcaption>
          </figure>
        </section>
        <section className="home-wasm wrap" aria-labelledby="wasm-title">
          <h2 id="wasm-title">One module. Your Mac and your browser.</h2>
          <p>
            A Volant extension is a small WebAssembly module. The file you
            install in Volant runs in its sandboxed helper on your Mac, and
            the very same file runs on the Try it page in a modern browser.
            The module never reaches the network itself: Volant fetches only
            the addresses you approve and hands it the answer.
          </p>
          <div className="home-wasm-links">
            <a href="/try">
              Run one in your browser <ArrowRight size={15} />
            </a>
            <a href="/docs/extensions">
              How extensions work <ArrowRight size={15} />
            </a>
            <a href="/extensions">
              {extensionCount === null
                ? 'Browse the catalog'
                : `Browse all ${extensionCount} extensions`}{' '}
              <ArrowRight size={15} />
            </a>
          </div>
        </section>
        <section className="home-bottom wrap">
          <div className="home-privacy">
            <ShieldCheck size={25} aria-hidden="true" />
            <h2>
              Private by design.{' '}
              <br />
              Check it yourself.
            </h2>
            <p>
              The Volant app runs in the App Sandbox with no network access.
              Updates, exchange rates, weather and AI providers go through
              separate signed helpers, each with one narrow job. Extensions run
              as WebAssembly in their own sandboxed helper and never reach the
              network themselves: Volant fetches only the sites you approve. No
              Volant account. No telemetry.
            </p>
            <div className="home-privacy-links">
              <a href={`${repositoryURL}/blob/main/docs/security-posture.md`}>
                How Volant is built <ArrowUpRight size={15} />
              </a>
              <a href="/docs/privacy-and-security">
                Read the privacy details <ArrowRight size={15} />
              </a>
            </div>
          </div>
          <section className="home-faq" id="details" aria-labelledby="faq-title">
            <h2 className="home-faq-title" id="faq-title">Good to know</h2>
            <Accordion>
              {questions.map(([q, a]) => (
                <AccordionItem key={q} value={q}>
                  <AccordionTrigger>{q}</AccordionTrigger>
                  <AccordionContent>
                    <p>{a}</p>
                  </AccordionContent>
                </AccordionItem>
              ))}
            </Accordion>
          </section>
        </section>
        <section className="home-download wrap" id="get">
          <div>
            <h2>One shortcut. No account. No telemetry.</h2>
            <DownloadFacts />
          </div>
          <a className="button" href={downloadURL} download>
            Download for Mac <ArrowRight size={18} />
          </a>
          <p className="home-brew">
            Prefer Homebrew?{' '}
            <code>brew install --cask mysticcoders/tap/volant</code>
          </p>
        </section>
      </main>
      <SiteFooter />
    </div>
  );
}
