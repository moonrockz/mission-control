// A guest of the suite `tests/extension-kits-acceptance`: an extension that
// uses only the outline function of the TypeScript kit. Its module has the
// export `outline_v1` and no other export of the contract.
//
// Its handler is the outline handler of the example `release-notes`, so the
// outline cases of the example are also its cases.

import { outline } from "../../../../kits/typescript/kit/outline";
import { partsOf } from "../../../../kits/examples/release-notes/typescript/src/notes";

export const outline_v1 = outline((request) => ({ parts: partsOf(request.text) }));
