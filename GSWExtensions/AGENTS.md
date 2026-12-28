# AGENTS.md - GSWExtensions Development Guidelines

GSWExtensions is a GSWeb framework providing additional dynamic elements and
components (error pages, stats pages, table components, IFrame, MetaRefresh,
Redirect, etc.) on top of the core GSWeb framework.

## What this directory builds

The same sources build under two framework names, selected by the `gswnames`
variable in `GNUmakefile`:

| `gswnames` | Framework built | Naming |
|------------|-----------------|--------|
| `gsw` | `GSWExtensions` | GSW names (`GSW*` classes, `.gswc` components) |
| `wo` / `all` | `WOExtensions` | WO names (`WO*` classes, `.wo` components), compiled with `-DGSWEB_WONAMES` |

`GSWExtWOCompatibility.h` includes `<GSWeb/GSWeb.h>` or
`<WebObjects/WebObjects.h>` depending on `GSWEB_WONAMES`.

## Canonical sources vs. build output

Edit only the canonical sources. Everything below is **generated** by
`Makefile.postamble` during the build and must never be edited by hand:

- `WO*.wo/` directories (top level and under `French.lproj/`) — generated from
  the corresponding `GSW*.gswc/` directories: copied, `.gswd` → `.wod` and
  `.gswi` → `.woo` renamed, `GSW*` class names sed-replaced with `WO*` using
  `GSWWOReplaceScript.sed` (itself generated from `../GSWeb/GSWWOCompatibility.h`).
  Removed by the `WO-components-clean` target.
- `WOLongResponsePage.h`, `WORedirect.h` — symlinks to `WOExtensions.h`,
  created from the `WO_HEADER_FILES` list in `GNUmakefile`. Do not create
  these manually; add the filename to `WO_HEADER_FILES` instead.
- `GSWWOReplaceScript.sed` — generated from the `#define GSW* WO*` mappings in
  `../GSWeb/GSWWOCompatibility.h`.
- `derived_src/`, `obj/`, `WOExtensions.framework/`, `GSWExtensions.framework/`
  — build artifacts.

The `.woo` files checked into the `.gswc` directories
(`WOCollapsibleComponentContent.woo`, `WODictionaryRepetition.woo`) are legacy
and unused; GSWeb only extracts encoding from them and we default to UTF-8.

## Canonical layout

- `GSW*.h` / `GSW*.m` — Objective-C classes (component subclasses such as
  `GSWExceptionPage`, `GSWLongResponsePage`, `GSWStatsPage`, and dynamic
  elements such as `GSWKeyValueConditional`).
- `GSW*.gswc/` — component bundles:
  - `.gswd` — component definition (element tree, bindings)
  - `.gswi` — component info (GSWeb version, encoding)
  - `.html` — component template
- `GSW*.api` — binding API declaration (`Required` / `Optional` bindings),
  e.g. `GSWTable.api`.
- `GSWExtensions.h` / `WOExtensions.h` — umbrella headers.
- `WebServerResources/` — images used by components (sort arrows, icons).
- `French.lproj/GSW*.gswc/` — localized component variants.
- `GNUmakefile`, `Makefile.preamble`, `Makefile.postamble` — build files.

## Adding a new component

1. Add the base name (without prefix/suffix) to `Extensions_COMPONENTS` in
   `GNUmakefile`. The `GSW*.gswc` and `WO*.wo` lists are derived from it
   automatically.
2. Create `GSWName.gswc/` with `.gswd`, `.gswi`, `.html`. Element classes
   inside `.gswd` use GSW names (`GSWGenericContainer`, `GSWRepetition`, …);
   the WO names are produced at build time by the sed script.
3. If the component needs an Objective-C class, create `GSWName.h` /
   `GSWName.m` and add them to `GSWExtensions_OBJC_FILES` and
   `GSWExtensions_HEADER_FILES` in `GNUmakefile`.
4. If a WO-named compatibility header is needed, add it to `WO_HEADER_FILES`;
   the symlink to `WOExtensions.h` is created automatically.
5. If the component has localized variants, add the base name to
   `Extensions_LOCALIZED_RESOURCE_FILES` and create
   `French.lproj/GSWName.gswc/`.
6. If the component needs images, add them to
   `GSWExtensions_WEBSERVER_RESOURCE_FILES` and place the files in
   `WebServerResources/`.

## Code style and memory management

Follow the rules in the repository root `AGENTS.md` (manual retain/release,
ASSIGN/RELEASE/DESTROY macros, no retain/autorelease pairs on convenience
constructors). Before writing or reviewing Objective-C code here, load the
`gnustep-base` skill; before editing any `.gswd` / `.html` component
template, load the `wodynamic-elements` skill.

Additional notes for this directory:

- New classes use the `GSW` prefix; the `WO` spelling only appears in
  generated output and in `WO_HEADER_FILES` compatibility headers.
- Do not include `$Revision$` or `$Date$` lines in new file headers.
- Method bodies end with `}`, not `};`.

## Copyright and Attribution

- Copyright (C) 1999-2002 Free Software Foundation, Inc.
- Written by: Manuel Guesdon <mguesdon@sbuilders.com>, 
David Ayers <d.ayers@inode.at>,
David Wetzel <dave@turbocat.de>

- License: GNU Library General Public License
