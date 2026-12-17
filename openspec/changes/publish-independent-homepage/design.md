# Design

## Context

Telescope copies the selected release to the root and to `latest/`. The Site
workflow tests only the development tree in a browser. v0.19.0 has the earlier
homepage and the guide section "Decision and DRY in Review".

## Goals / Non-Goals

**Goals**

Publish one current introduction with stable installation and reference links.
Retain the approved story, pictures and accessibility checks.

**Non-Goals**

No redesign, separate deployment, release publication or change to release assets.

## Decisions

### SITE-1. Use the checked page from main

After Telescope assembles the trees, use the unlabelled next index as the root
index. Rebase local navigation and the page base to the root. Keep the root
canonical address independent. Isolate landing resources under a reserved
directory and fail on a collision. Keep shared release files and search intact.
Leave the existing pre-release fallback alone.

### SITE-2. Identify differences at the point of use

Compare Home and Review pictures with the release and check the Delivery checks
section in the release guide. Label differences and link to the matching guides
on next. Keep the older guide available. Remove preview labels when the release
has the same content. Keep all other guide links stable and fail on broken links.

### SITE-3. Check the result

Exercise assembly with different release pages and run the browser checks on the
assembled root before Pages upload. Test the version selector and preview links.
The result depends on HTML, files and browser behavior, so runtime fixtures give
the evidence. No public contract or new dictionary concept is needed.

## Risks / Trade-offs

| Risk | Mitigation |
| --- | --- |
| An archive overwrites the introduction | Apply the same last step on every assembly, including release dispatch. |
| A phone picture or font still uses release bytes | Check responsive sources and font loading at the root. |
| A link crosses versions by mistake | Allow only labelled preview destinations and check their fragments. |

## Migration Plan

Deploy with the next normal Site run. A revert and another Site run restore the
previous root. Both paths use existing archives.

## Open Questions

None.

## Review

The independent adversarial reviewer checked the proposal against `963362b4`.
Telescope adds a canonical link to latest and a banner to the next page.
Check one root canonical and an empty banner at the root with v0.19.0. Keep the
assembly fixtures in the native site tests that run on pull requests, because
only a Pages build downloads the release archives.

The independent code reviewer found that the browser test could miss a removed
Delivery checks preview. The test now checks the stable fragment and the preview
in the Deliver step. Removing the preview from the assembled v0.19.0 page failed
that test. Restoring the page passed it. The independent product and UI review
found no material issue in the assembled page or its desktop and phone views.

The assembly used the 16 eligible releases through v0.19.0. The root had one
canonical link to the public homepage and no banner. The next tree kept its
warning. The root assets matched the v0.19.0 archive, and the two-release
fixture kept the main introduction when the selected release changed.
