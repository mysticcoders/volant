import type { ReactNode } from 'react';

export type DocField = { name: string; value: string; children: ReactNode };

/** A reference table: a field's name, a short second column (what it accepts unless named), and what it does. */
export function DocFields({
  fields,
  heading = 'Field',
  valueHeading = 'Accepts',
}: {
  fields: DocField[];
  heading?: string;
  valueHeading?: string;
}) {
  return (
    <div className="docs-table-scroll">
      <table className="docs-table">
        <thead>
          <tr>
            <th>{heading}</th>
            <th>{valueHeading}</th>
            <th>What it does</th>
          </tr>
        </thead>
        <tbody>
          {fields.map((field) => (
            <tr key={field.name}>
              <td>
                <code>{field.name}</code>
              </td>
              <td>{field.value}</td>
              <td>{field.children}</td>
            </tr>
          ))}
        </tbody>
      </table>
    </div>
  );
}
