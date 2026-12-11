# Diagrams

BeenAround's architecture and workflow diagrams will be maintained in Draw.io (diagrams.net).

Diagram work is deferred. The folders below are reserved for future source files and exports; no completed diagrams are included yet.

| Directory | Purpose |
| --- | --- |
| [`structural/`](structural/) | Architecture, component, class, and database relationship diagrams |
| [`behavioral/`](behavioral/) | Use case, sequence, activity, and state diagrams |
| [`exports/structural/`](exports/structural/) | SVG exports of structural diagrams |
| [`exports/behavioral/`](exports/behavioral/) | SVG exports of behavioral diagrams |

## File convention

Each diagram will have one editable `.drawio` source file and an exported `.svg` image with the same base name. Keep both in Git when a diagram is published. The Draw.io file is the source of truth; edit it and regenerate the SVG rather than editing the export separately.

For example:

```text
structural/domain-model.drawio
exports/structural/domain-model.svg
```

Reference exported SVG files in Markdown so GitHub readers can view them without opening diagrams.net. Link to the `.drawio` file when readers may need to edit the diagram.

Diagrams must reflect the implementation and follow UML conventions where applicable. Do not create or embed placeholder diagrams as though they describe shipped functionality.
