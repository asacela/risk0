export type Flags = { newHeader: boolean };

export function headerLabel(name: string, flags: Flags): string {
  return `Hi, ${name}`;
}
