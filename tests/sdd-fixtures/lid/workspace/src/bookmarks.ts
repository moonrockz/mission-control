export interface Bookmark {
  address: string;
  title: string;
  savedAt: number;
}

export type SaveResult = { kind: "saved" } | { kind: "duplicate"; existing: Bookmark };

export class BookmarkService {
  private readonly byAddress = new Map<string, Bookmark>();

  // @spec BKMK-SAVE-001, BKMK-SAVE-002
  save(address: string, title: string, now: number): SaveResult {
    const existing = this.byAddress.get(address);
    if (existing !== undefined) {
      return { kind: "duplicate", existing };
    }
    this.byAddress.set(address, { address, title, savedAt: now });
    return { kind: "saved" };
  }

  // @spec BKMK-LIST-001
  list(): Bookmark[] {
    return [...this.byAddress.values()].sort((a, b) => b.savedAt - a.savedAt);
  }
}
