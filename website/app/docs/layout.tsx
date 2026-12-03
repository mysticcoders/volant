import { DocsSidebar } from '@/components/docs-sidebar';
import { SiteShell } from '@/components/site-shell';
import './docs.css';

export default function DocsLayout({
  children,
}: Readonly<{ children: React.ReactNode }>) {
  return (
    <SiteShell
      sidebar={<DocsSidebar />}
      layoutClassName="docs-shell wrap"
      mainClassName="docs-main"
    >
      {children}
    </SiteShell>
  );
}
