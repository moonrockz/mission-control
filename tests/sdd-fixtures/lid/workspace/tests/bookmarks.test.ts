import { BookmarkService } from "../src/bookmarks";

// @spec BKMK-SAVE-001
test("saves a new address with its title", () => {
  const service = new BookmarkService();
  expect(service.save("https://example.org/maps", "Maps", 1)).toEqual({ kind: "saved" });
  expect(service.list().map((b) => b.title)).toEqual(["Maps"]);
});

// @spec BKMK-SAVE-002
test("keeps the first bookmark for a duplicate address", () => {
  const service = new BookmarkService();
  service.save("https://example.org/maps", "Maps", 1);
  const result = service.save("https://example.org/maps", "Map site", 2);
  expect(result.kind).toBe("duplicate");
  expect(service.list().map((b) => b.title)).toEqual(["Maps"]);
});

// @spec BKMK-LIST-001
test("lists the newest bookmark first", () => {
  const service = new BookmarkService();
  service.save("https://example.org/maps", "Maps", 1);
  service.save("https://example.org/news", "News", 2);
  expect(service.list().map((b) => b.title)).toEqual(["News", "Maps"]);
});
