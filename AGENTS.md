# Contributor workflow

- This tree contains the current module source, selected runtime assets, final
  editable asset sources, portable build tools and a small public test suite.
- Do not commit DLLs, build outputs, caches, logs, private flight recordings,
  experiments, earlier Blender revisions or personal machine configuration.
- Generated output goes to the external directory in `development-workdir.json`,
  resolved relative to the repository root, under its `build/` subdirectory.
  Local overrides must stay untracked. See `Doc/DevelopmentStorageCleanup.md`.
- Keep the combined external workdir below 70 GB (decimal), with headroom before
  large builds/copies. Avoid full source snapshots when hashes and focused evidence
  suffice. Never discard recordings, historical evidence or rollback backups merely
  to meet the budget; use reviewed, reversible preservation if space is needed.
- After each user-validated aircraft revision is committed, verify the commit
  against the tested runtime and delete superseded untagged work-in-progress
  backup and staging copies. Keep the latest validated commit's matched runtime
  as the baseline for ongoing work, plus every tagged and released version.
  Until the next revision is validated and committed, preserve its active trial
  and rollback to that baseline. A build or deployment alone never triggers cleanup.
  Inventory and hash-check each copy against its receipt, exclude links, active
  writes and uncertain ownership, and journal the exact files retired outside
  Git. Preserve original receipts, provenance, recordings and unique evidence.
  Never change a simulator installation or profile during retention cleanup.
- Keep proprietary DCS binaries and the official EDM exporter outside this tree.
  Preserve licences, copyright attribution and dependency compatibility gates.
- Never install or change personal DCS profiles as a build/test side effect.
- Build, test and package locally; publish approved ZIPs/checksums manually to
  GitHub releases, not Git. No CI pipelines or runners are configured; adding
  them requires a separate request. Do not register the user's PC as a runner.
- Building a new DLL does not establish native flight or ABI acceptance. Keep
  focused tests honest about their coverage.
- Read `Doc/DCSCompatibility.md` before changing supported-version claims. Native
  compatibility is maintained by the component producer.
- Native avionics source/build/audit tools live in the separate local private
  `DCS-NativeAvionics` repository. This tree builds FM and consumes only explicitly
  selected hash-verified bundles; see `Doc/TrialWorkflow.md`. Retain native source
  and provenance as confidential internal build/audit inputs, NOT public payloads.
  NEVER publish private native source in this repository, release ZIPs, separate
  archives, expanded source folders or other generated artifacts. Flight approval
  and package/tag requests do not authorize its disclosure.
- Intended public boundary: GPL-3 FM source and native DLL binaries only. This is
  a packaging requirement. Project-owned original native material uses WTFPL v2,
  not the FM's GPL-3; third-party dependencies retain their separate licences.
- ZIP payload rule: ONLY the exact tested `AH-6L/` runtime folder. No added source,
  provenance folders, manifests, build inputs or installation notes outside it.
  Compare the whole ZIP inventory and every file hash with the approved staged
  candidate and owned installation. Emit a checksum beside the ZIP; keep all
  native source/provenance and approval receipts internal. Never rebuild or edit
  the runtime while packaging. Publication remains a separate authorized action.
- Keep aircraft documentation at the component-consumer boundary. Native
  implementation/research and producer tooling instructions belong with the
  component source. Preserve attribution, licences, source-delivery obligations
  and honest compatibility/acceptance limits in public documentation.
- Preferred acceptance flow: fresh builds, explicit owned-module deployment via
  `Build/trial.py`, user flight test, then approval-gated packaging of exactly the
  tested bytes. The installation is a replaceable test artifact with rollback,
  not source. No automatic install from ordinary builds, and never infer human
  approval from compilation or offline checks. See `Doc/TrialWorkflow.md`.
