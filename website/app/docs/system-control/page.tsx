// oxlint-disable next/no-html-link-for-pages -- vinext 1.0.0-beta.5's next/link throws in the
// production build, leaving internal navigation dead. Plain anchors until fixed upstream.
import type { Metadata } from 'next';

import { adjacentDocs } from '../docs-nav';
import { DocFooterNav } from '@/components/doc-footer-nav';

export const metadata: Metadata = {
  title: 'System control — Volant docs',
  description:
    'Change volume, switch audio routes, list connected Bluetooth devices, and join Wi-Fi networks from the launcher.',
  alternates: { canonical: 'https://usevolant.com/docs/system-control' },
};

export default function SystemControl() {
  return (
    <>
      <p className="docs-breadcrumb">
        <a href="/docs">Docs</a> / System control
      </p>
      <h1>System control</h1>
      <p className="docs-lede">
        Volume, audio routes, Bluetooth, and Wi-Fi, all through public APIs
        inside the app sandbox. Keep your Mac awake, switch Light and Dark,
        pick a color on screen, or open System Settings from the keyboard. No
        Accessibility grant is needed.
      </p>

      <h2>Volume</h2>
      <p>
        Type <code>volume</code> or <code>vol</code> to see the volume commands
        and your current default output.
      </p>
      <div className="docs-table-scroll">
        <table className="docs-table">
          <thead>
            <tr>
              <th>Command</th>
              <th>Effect</th>
            </tr>
          </thead>
          <tbody>
            <tr>
              <td>
                <code>volume up</code> / <code>volume down</code>
              </td>
              <td>Adjusts by five percentage points.</td>
            </tr>
            <tr>
              <td>
                <code>volume 40</code> or <code>volume 40%</code>
              </td>
              <td>Sets an exact level.</td>
            </tr>
            <tr>
              <td>
                <code>mute</code> / <code>unmute</code>
              </td>
              <td>Explicit actions, not a toggle.</td>
            </tr>
          </tbody>
        </table>
      </div>
      <p>
        Return applies the selected action and keeps the launcher open, so you
        can adjust repeatedly. An invalid percentage never produces an
        actionable row.
      </p>
      <p>
        Volume changes keep your existing mute state, and channels scale
        together to preserve balance. The level shown is read back from the
        hardware; it refreshes on a query or an action, not continuously while
        another app changes it. Outputs that do not support software volume —
        common on digital connections — are labeled as such and explained rather
        than silently failing.
      </p>
      <p>
        While dictation is listening, Volant lowers your current output to a
        fifth of its volume so playback doesn’t compete with your voice, and
        puts it back when listening stops, whether you finished, cancelled, or
        dictation failed. If you change the volume yourself in the meantime,
        your new level is kept. Muted outputs, outputs without software volume,
        and outputs that are already nearly silent are left alone, and mute is
        never changed. If sound moves to another output mid-dictation, the
        original output is restored right away and the new one isn’t touched.
        A restore that fails is reported in the launcher, or, for dictation
        started with the Dictate Text shortcut, in its small floating
        indicator. Turn this off with{' '}
        <strong>Lower volume while dictating</strong> in Settings → Dictation.
        A short sound plays when dictation starts listening, before the volume
        drops, and another once it stops; turn them off with{' '}
        <strong>Play sounds when dictation starts and stops</strong>.
        None of this needs Accessibility; only the separate, opt-in Type at the
        cursor dictation output does, and the
        opt-in Search Menu Items command.
      </p>
      <p>
        <strong>Vocabulary</strong> in Settings → Dictation teaches dictation
        the names and technical terms it gets wrong. Add a word such as
        Kubernetes, with anything it&rsquo;s heard as instead, and every
        phrase is corrected as you speak. Import a text file with one word per
        line, or heard and written pairs. <strong>Also fix close
        matches</strong> catches words that sound like one of yours, such as
        &ldquo;Kubernitz&rdquo;, but only words the spell checker doesn&rsquo;t
        know; a mishearing made of real words still needs to be listed. The
        list stays in Volant&rsquo;s settings, syncs with iCloud when settings
        sync is on, and is never logged.
      </p>
      <p>
        Dictation writes numbers, punctuation and lists.
        &ldquo;Twenty five&rdquo; becomes 25, &ldquo;comma&rdquo; and
        &ldquo;question mark&rdquo; become marks, and &ldquo;first&hellip;
        second&hellip;&rdquo; or &ldquo;new line&rdquo; become lines. Numbers
        are English; spoken punctuation also works in Spanish, French, German,
        Italian and Portuguese. Turn it off with{' '}
        <strong>Format numbers, punctuation and lists</strong> in Settings →
        Dictation.
      </p>
      <p>
        Off by default,{' '}
        <strong>Clean up with Apple Intelligence</strong> runs Apple&rsquo;s
        on-device model over a finished dictation to resolve spoken
        corrections, such as &ldquo;seven, no, eight&rdquo;, and drop repeated
        words. Volant keeps the result only when every change can be checked
        against what you said; otherwise the dictation stays as heard. It
        needs an eligible Mac with Apple Intelligence on, adds up to two
        seconds, and nothing leaves your Mac.
      </p>
      <p>
        Words show up while you speak, about half a second after you say
        them, and Type while speaking types each phrase as it settles.
      </p>
      <p>
        Off by default, choose{' '}
        <strong>Parakeet</strong> under <strong>Speech engine</strong> in
        Settings → Dictation to dictate with the Parakeet speech model instead
        of Apple&rsquo;s. Download it once (about 630 MB, from Hugging Face);
        words appear about half a second after you say them, and the finished
        text is written from the whole recording when you stop, so with Type
        while speaking it types once at the end. Parakeet runs on your Mac in
        a helper with no network access, and it also works on macOS 15, where
        Apple&rsquo;s engine isn&rsquo;t available.
      </p>
      <p>
        New in 0.4.10: dictation keeps listening when the microphone changes
        while you speak, as when AirPods switch to their headset microphone,
        and it waits a moment for a new microphone to be ready instead of
        failing. The first word said during a switch can still be missed.
      </p>
      <div className="docs-note">
        <p>
          <code>vol</code>, <code>volume</code>, <code>mute</code>, and{' '}
          <code>unmute</code> are reserved ahead of your aliases and quicklinks,
          so a Raycast import will tell you if it had to skip one of those
          names.
        </p>
      </div>

      <h2>Audio devices</h2>
      <p>
        <code>audio</code>, <code>output</code>, and <code>input</code> list
        eligible audio routes, and you can filter by name —{' '}
        <code>output airpods</code> or <code>audio input mac</code>. Your
        current input and output are marked independently, and switching one
        direction never changes the other.
      </p>
      <p>
        Switching re-resolves the device&rsquo;s stable identifier before
        acting, so a recycled system device ID cannot send audio somewhere
        unexpected. This does not connect disconnected Bluetooth headphones, and
        no recording ever happens.
      </p>

      <h2>Bluetooth</h2>
      <p>
        <code>bluetooth</code> or <code>bt</code> lists connected paired
        devices. This is not a complete inventory of every nearby or unpaired
        peripheral. Selecting a device opens Bluetooth Settings to manage it —
        Volant does not connect or disconnect devices itself.
      </p>

      <h2>Wi-Fi</h2>
      <p>
        <code>wifi</code> scans visible networks and filters by name. Your
        current network is marked, and duplicate access points sharing an SSID
        and security type collapse to the strongest signal. Scan results live
        only in memory, with a fifteen-second freshness window.
      </p>
      <p>
        Open and WPA/WPA2/WPA3 Personal networks can be joined directly, using a
        native secure field inside the launcher.{' '}
        <strong>Use Saved Password</strong> explicitly requests that
        SSID&rsquo;s password from your Keychain. Hidden and enterprise networks
        hand off to System Settings.
      </p>
      <p>
        Passwords are never stored in Volant&rsquo;s configuration, history, or
        logs, and a password you type manually is not silently saved to the
        Keychain.
      </p>

      <h2>Keep awake</h2>
      <p>
        Type <code>caffeinate</code> to keep your Mac and its display awake,
        optionally for a duration, such as <code>caffeinate 30m</code>. The
        display stays on and unlocked unless you turn off{' '}
        <strong>Keep display on and unlocked</strong> in Settings → General.
        Add <code>system</code> or <code>display</code> to choose for one
        session. The launcher shows the active state and offers Stop. This
        does not change your saved power settings.
      </p>
      <p>
        To keep your Mac awake whenever Volant is open, turn on{' '}
        <strong>Keep Mac awake while Volant runs</strong> in Settings → General
        → Caffeinate. Caffeinate starts when Volant opens and ends when it
        quits, in the mode <strong>Keep display on and unlocked</strong>{' '}
        chooses. Stopping Caffeinate yourself, with{' '}
        <code>caffeinate off</code> or the cup, pauses it until you next open
        Volant.
      </p>
      <h2>Listening servers</h2>
      <p>
        Type <code>servers</code> or <code>ports</code> to see the local
        servers you&rsquo;re running: one row per port, with the runtime
        (Node.js, Python, Java, Ruby, PostgreSQL and others), the folder it
        was started in, its process ID and how long it has been running. Dev
        servers come first, then other apps of yours that listen on a port.
        Each row says <strong>Local</strong> when only this Mac can reach it,
        or <strong>Network</strong> when other machines can.
      </p>
      <p>
        Return opens <code>http://localhost:</code> and the port in your
        browser, and Command-Return copies that URL. Actions (Command-K) also
        copy the port or process ID, or show the program in Finder. Type more
        to filter by port, runtime or folder, such as{' '}
        <code>servers 3000</code> or <code>servers api</code>. macOS&rsquo;s own
        services, such as AirPlay Receiver, appear only with{' '}
        <code>servers all</code>. Volant only lists servers; it doesn&rsquo;t
        stop them.
      </p>
      <h2>Git worktrees</h2>
      <p>
        Type <code>worktrees</code> or <code>wt</code> to see
        the git worktrees on your Mac, largest first, with each one&rsquo;s
        size, uncommitted changes and the age of its last commit. Worktrees a
        dev server or agent is working in come first under{' '}
        <strong>In Use</strong>; ones whose folder is gone are listed under{' '}
        <strong>Stale</strong>. Volant looks in folders such as{' '}
        <code>~/workspace</code>, <code>~/Developer</code>, <code>~/src</code>{' '}
        and <code>~/code</code>, and in the folders your servers and agents
        are working in. Type more to filter by repository, branch or path, or{' '}
        <code>worktrees stale</code> for stale ones only.
      </p>
      <p>
        Return shows a worktree in Finder and Command-Return copies its path.
        Actions (Command-K) open it in Terminal, copy its branch name, or{' '}
        <strong>Remove Worktree&hellip;</strong>, which asks first; Return
        never removes anything. Right before removing, Volant checks again
        that the worktree hasn&rsquo;t changed, isn&rsquo;t locked, has no
        program working inside it, and has no commits only it holds. It saves
        uncommitted changes and new files to Application Support &rsaquo;
        Volant &rsaquo; Worktree Backups, keeps the branch, and removes the
        folder. Files git ignores, such as build output or a{' '}
        <code>.env</code> file, are deleted with it. On a stale row,{' '}
        <strong>Prune Stale Worktrees</strong> clears git&rsquo;s records of
        folders that are already gone.
      </p>
      <h2>System Settings</h2>
      <p>
        Search for a settings pane, such as Displays or Login Items, and press
        Return to open it. These are pane links, not a search through every
        individual macOS setting.
      </p>
      <h2>System commands</h2>
      <p>
        Search for <code>lock</code>, <code>sleep</code>, or{' '}
        <code>screen saver</code> to lock the screen, sleep the Mac or displays,
        or start the screen saver. Restart, Shut Down, and Log Out ask macOS to
        show its own confirmation dialog. The launcher hides before acting and
        reports failures. Lock Screen and Sleep Displays can have their own
        global shortcuts.
      </p>
      <p>
        Type <code>dark mode</code>, <code>light mode</code> or{' '}
        <code>toggle appearance</code> to switch macOS between Light and Dark,
        and <code>menu bar</code> to turn automatic menu bar hiding on or off.
        The row says which mode is on now, and the launcher stays open after
        Return so you can switch back. Volant asks System Events to make the
        change, so macOS asks once whether Volant may control System Events.
        The menu bar command switches between hiding always and never; the
        desktop-only and full-screen-only choices stay in System Settings.
      </p>

      <h2>Pick Color</h2>
      <p>
        Type <code>color picker</code> or <code>pick color</code> and press
        Return. The launcher steps aside and macOS shows its magnifying loupe;
        click any pixel on screen. The launcher comes back with the color as
        HEX, RGB, HSL and OKLCH, HEX selected, and Return copies the one you
        choose. <strong>Pick Another Color</strong>, just below, opens the
        loupe again. Escape in the loupe cancels without copying anything. No
        permission is needed: macOS hands Volant only the color you clicked,
        never a picture of your screen.
      </p>

      <h2>Camera</h2>
      <p>
        Type <code>camera</code> to open a small, mirrored preview from your
        Mac&rsquo;s camera, handy before a call. Press Escape or close the
        window to stop the camera. Nothing is recorded, saved or sent.
      </p>
      <h2>Permissions</h2>
      <p>
        Bluetooth uses its own sandbox entitlement and system consent. Reading
        Wi-Fi network <em>names</em> requires Location authorization on macOS —
        connectivity commands request that authorization but never request
        coordinates. Both are asked for on first use, and
        denying either produces guidance plus a System Settings action rather
        than a broken screen.
      </p>
      <p>
        The camera and the appearance and menu bar commands work the same way:
        macOS asks for Camera access the first time you open the camera, and
        for permission to control System Events the first time you switch
        appearance or menu bar hiding, never at launch. If you decline, the
        launcher says so and offers the matching Privacy &amp; Security pane.
        Volant automates no other app.
      </p>

      <DocFooterNav {...adjacentDocs('system-control')} />
    </>
  );
}
