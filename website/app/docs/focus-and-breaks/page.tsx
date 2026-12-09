// oxlint-disable next/no-html-link-for-pages -- vinext 1.0.0-beta.5's next/link throws in the
// production build, leaving internal navigation dead. Plain anchors until fixed upstream.
import type { Metadata } from 'next';

import { adjacentDocs } from '../docs-nav';
import { DocFooterNav } from '@/components/doc-footer-nav';

export const metadata: Metadata = {
  title: 'Focus and Breaks — Volant docs',
  description:
    'Block distracting apps and websites while you work on one goal, and get reminded to step away with Breaks.',
  alternates: { canonical: 'https://usevolant.com/docs/focus-and-breaks' },
};

export default function FocusAndBreaks() {
  return (
    <>
      <p className="docs-breadcrumb">
        <a href="/docs">Docs</a> / Focus and Breaks
      </p>
      <h1>Focus and Breaks</h1>
      <p className="docs-lede">
        Focus keeps distracting apps and websites out of reach while you work
        on one thing. Breaks reminds you to step away. Both arrived in 0.4.0.
      </p>

      <h2>Start a Focus session</h2>
      <p>
        Type <code>focus</code> and choose <strong>Start Focus Session</strong>.
        Set a goal, a length (15 to 90 minutes, or until you end it) and what
        to block: apps, websites, or ready-made categories such as Social Media,
        News, Video and Streaming, Shopping, Messaging and Mail. Volant
        remembers the setup, so next time <strong>Start with Last Setup</strong>{' '}
        or <code>focus 25m write the newsletter</code> starts at once. You can
        also set a <strong>Toggle Focus Session</strong> shortcut in Settings →
        Keyboard Shortcuts.
      </p>
      <p>
        While a session runs, <code>focus</code> offers Pause, Resume, Complete,
        Edit and End. A session keeps running if Volant restarts.
      </p>

      <h2>What blocking does</h2>
      <ul>
        <li>
          <strong>Apps</strong> on your list are hidden as soon as they come to
          the front. Volant never quits them, so nothing you were doing is lost.
        </li>
        <li>
          <strong>Websites</strong> are blocked in Safari, Google Chrome, Brave,
          Brave Origin and Vivaldi. When the browser in front shows a blocked
          site, Volant swaps the tab for a blank page, and puts the page back
          when you snooze it, pause or end the session. A site blocks its
          subdomains too: <code>x.com</code> also blocks{' '}
          <code>mobile.x.com</code>. Firefox can&rsquo;t be supported, because
          it doesn&rsquo;t let other apps read its tabs.
        </li>
        <li>
          A reminder shows what was blocked and your goal, with{' '}
          <strong>Snooze 3 Minutes</strong> for just that app or site. Change
          the snooze length in Settings → General → Focus.
        </li>
      </ul>
      <div className="docs-note">
        <p>
          Volant checks only the browser in front, about once a second, so a
          blocked page can appear briefly before it&rsquo;s blanked. A blocked
          site in a background tab is caught when you switch to it. Focus is
          separate from macOS Focus and doesn&rsquo;t silence notifications.
        </p>
      </div>

      <h2>Where the timer shows</h2>
      <p>
        On a MacBook with a camera notch, the session sits around the notch: the
        time on one side, and the controls when you rest the pointer on it.
        Reminders drop out of the notch. On other screens it shows as a small
        floating bar you can drag anywhere. Choose <strong>Show In</strong> from
        its menu to pick the notch, the floating bar or the menu bar.
      </p>

      <h2>Breaks</h2>
      <p>
        Breaks is off until you turn it on in Settings → General → Breaks or
        with <code>break</code> in the launcher. By default it suggests a
        5-minute break after every 45 minutes, with a heads-up a minute before
        that offers Postpone and Skip.
      </p>
      <ul>
        <li>
          <strong>Active time</strong> counts only the time you&rsquo;re at
          your Mac; being away for a full break counts as taking one.{' '}
          <strong>Clock time</strong> keeps a fixed rhythm instead.
        </li>
        <li>
          <strong>Gentle</strong> shows a small reminder, <strong>Standard</strong>{' '}
          covers every display with a countdown, and <strong>Strict</strong>{' '}
          asks you to hold Skip for a few seconds. There&rsquo;s always a way
          out, and the overlay never outlives Volant.
        </li>
        <li>
          A break waits while another app is recording from your microphone,
          so it won&rsquo;t interrupt a call, and a running Focus session
          pauses for the break. New in 0.4.11: a camera on its own, such as
          FaceTime open with no call, no longer holds a break, and the Breaks
          status names the app using the microphone, such as &ldquo;Waiting
          for the microphone, in use by Zoom&rdquo;. On macOS before 14, any
          running camera or microphone still holds a break.
        </li>
      </ul>
      <p>
        Settings &rsaquo; Your Volant shows your breaks, with
        how many you took and skipped today, how long they lasted, and your
        break time for each of the last seven days. History stays on your Mac
        for 90 days. Turn on Alert my iPhone and Apple Watch, and Volant for
        iPhone tells you when a break starts and when it&rsquo;s over, on your
        watch too, through your own iCloud. It works with the Volant for iPhone
        public beta on TestFlight.
      </p>

      <h2>Privacy</h2>
      <p>
        Volant asks macOS once per browser for permission to read its current
        tab. Addresses are compared on your Mac while a session blocks
        websites, and are never saved, logged or synced; only the address of a
        tab Volant blanked is kept, in memory, to put it back. Breaks reads how
        long your Mac has been idle and whether an app is recording from the
        microphone, and names that app only to show why a break waits, never
        what any device captures. Break history keeps only when each break
        started and how long it lasted, on your Mac, and phone alerts send only
        a break&rsquo;s start and end time through your iCloud. See{' '}
        <a href="/docs/privacy-and-security">Privacy and security</a>.
      </p>

      <DocFooterNav {...adjacentDocs('focus-and-breaks')} />
    </>
  );
}
