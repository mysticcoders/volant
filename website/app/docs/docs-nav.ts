export type DocLink = {
  slug: string;
  title: string;
  summary: string;
};

export type DocGroup = {
  group: string;
  links: DocLink[];
};

export const docGroups: DocGroup[] = [
  {
    group: 'START HERE',
    links: [
      {
        slug: 'getting-started',
        title: 'Getting started',
        summary:
          'Install Volant, summon it for the first time, and find your configuration.',
      },
      {
        slug: 'configuration',
        title: 'Configuration',
        summary:
          'Every key in config.json, matching the example that ships inside the app.',
      },
    ],
  },
  {
    group: 'EVERYDAY USE',
    links: [
      {
        slug: 'launcher',
        title: 'The launcher',
        summary:
          'Search apps, files, and contacts, calculate and convert, and join today’s meetings.',
      },
      {
        slug: 'calculator',
        title: 'The calculator',
        summary:
          'Arithmetic, percentages, units, time zones, dates, colors and currency, answered as you type.',
      },
      {
        slug: 'notes',
        title: 'Notes',
        summary:
          'A floating Markdown window with live styling, backed by ordinary .md files.',
      },
      {
        slug: 'clipboard-and-snippets',
        title: 'Clipboard and snippets',
        summary:
          'Encrypted clipboard history, a queue for pasting in order, and reusable snippets.',
      },
      {
        slug: 'file-shelf',
        title: 'File Shelf',
        summary:
          'Hold files in a floating window, then drag them into another app.',
      },
      {
        slug: 'system-control',
        title: 'System control',
        summary:
          'Audio, connectivity, keep-awake, Settings, and upcoming system commands.',
      },
      {
        slug: 'focus-and-breaks',
        title: 'Focus and Breaks',
        summary:
          'Block distracting apps and websites while you work, and get reminded to step away.',
      },
      {
        slug: 'shortcuts',
        title: 'Apple Shortcuts',
        summary:
          'Run a saved shortcut from a quicklink, optionally passing typed text.',
      },
    ],
  },
  {
    group: 'COMPARE',
    links: [
      {
        slug: 'volant-vs-raycast',
        title: 'Volant vs Raycast',
        summary:
          'Price, accounts, extensions and agents, and where Raycast is ahead.',
      },
      {
        slug: 'volant-vs-alfred',
        title: 'Volant vs Alfred',
        summary:
          'Clipboard history, snippets, workflows and agents, and where Alfred is ahead.',
      },
    ],
  },
  {
    group: 'GOING FURTHER',
    links: [
      {
        slug: 'agents',
        title: 'Agents',
        summary:
          'Herdr questions, Rex panes, coding agents, API and local models, and context you choose.',
      },
      {
        slug: 'importing-from-raycast',
        title: 'Importing from Raycast',
        summary:
          'Bring snippets, quicklinks, aliases, hotkeys, and notes across from an export.',
      },
      {
        slug: 'extensions',
        title: 'Extensions',
        summary:
          'Install extensions, choose what each may reach, and turn them off.',
      },
      {
        slug: 'privacy-and-security',
        title: 'Privacy and security',
        summary:
          'Sandboxing, permissions, encryption, and what never leaves your Mac.',
      },
    ],
  },
  {
    group: 'DEVELOPERS',
    links: [
      {
        slug: 'build-extensions',
        title: 'Build an extension',
        summary:
          'What extensions can do, how they work, and which languages you can use.',
      },
      {
        slug: 'first-extension',
        title: 'Your first extension',
        summary:
          'From an empty folder to live stories in the launcher.',
      },
      {
        slug: 'test-extensions',
        title: 'Test and debug',
        summary:
          'Run a module from the command line and understand each error.',
      },
      {
        slug: 'extension-manifest',
        title: 'Manifest reference',
        summary:
          'Every field in manifest.json, with its limits.',
      },
      {
        slug: 'extension-requests',
        title: 'Requests and rows',
        summary:
          'The JSON an extension receives and returns.',
      },
      {
        slug: 'extension-permissions',
        title: 'Permissions',
        summary:
          'Websites, tokens, the clipboard, location and saved data.',
      },
      {
        slug: 'extension-examples',
        title: 'Examples',
        summary:
          'Open-source extensions to learn from.',
      },
      {
        slug: 'publish-extensions',
        title: 'Publish',
        summary:
          'Share an extension or submit it to the catalog.',
      },
    ],
  },
];

export const allDocLinks: DocLink[] = docGroups.flatMap((group) => group.links);

export function adjacentDocs(slug: string) {
  const index = allDocLinks.findIndex((link) => link.slug === slug);
  return {
    previous: index > 0 ? allDocLinks[index - 1] : undefined,
    next:
      index >= 0 && index < allDocLinks.length - 1
        ? allDocLinks[index + 1]
        : undefined,
  };
}
