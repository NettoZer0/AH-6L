# Private native source and release policy

**DCS-NativeAvionics source must NEVER be published.** This applies to direct Git
publication, copying into the aircraft repository, release ZIPs, expanded source
folders, nested/separate source archives and other generated artifacts. Flight
approval, a package request or a release tag is not permission to disclose it.

## Intended distribution split

The owner's requested boundary is **GPL-3 FM source plus native DLL binaries
only**, with no private DCS-NativeAvionics source in any public payload. This is
the intended packaging boundary, not by itself a licence grant for the native
components or proof that the current implementation may be distributed that way.

The current producer `LICENSE` declares GPLv3, its README identifies adapted GPL
DCS-Avionics material, and native source files carry `GPL-3.0-only` notices.
Before reopening public delivery, the producer must document rights that permit
the proposed binary-only distribution for the actual components and dependencies,
or replace/remove affected material. Do not erase those notices or relabel
third-party code merely to match the desired delivery format.

## Archive contract

The ZIP contains **only `AH-6L/`**, with exactly the runtime files and bytes deployed
for the approved test. It is a copy, not a rebuild or a modified release variant.

- Use `Build/trial.py package` for release preparation. It verifies the owned
  installation, immutable staged candidate and matching user approval first.
- Archive the staged runtime whose complete inventory matches that installation.
  Do not copy an arbitrary live directory, silently filter unknown installed files
  or add anything beyond the selected runtime.
- No `Source/`, `Provenance/`, root `INSTALL.txt`, source ZIP, private manifest,
  approval receipt or extra licence file is added by the packager. Existing
  runtime licences/notices are copied unchanged with the rest of `AH-6L/`.
- Hash-check every archived file and reject added/missing/changed files, links,
  development paths and internal native artifacts. Emit the ZIP's `.sha256`
  beside it. Never overwrite an existing archive or checksum.
- Retain native source companions, manifests, licences, provenance and build/test
  receipts internally. Validation may read them, but must not copy them into the ZIP.
- Matching aircraft/FM source is identified by the release source tag, not by
  inserting private native source into the runtime archive.

Earlier source-inclusive ZIPs remain internal evidence, not approved artifacts
under this layout. Preserve their bytes/checksums/receipts; create a fresh output
path rather than silently replacing or relabeling them.

## Distribution rights are separate from archive format

This confidentiality rule does not remove GPL or other dependency obligations.
Keep licences, attribution and accurate provenance. If distributing a component
requires corresponding-source disclosure that confidentiality forbids, **stop
public packaging/publication** until a documented rights-compliant solution
exists. Merely stripping source from the same covered DLL delivery is not an
assumed solution. Rights clearance/relicensing or replacing/removing affected
components requires a separately reviewed plan.

The user reports that the initial public release history was squashed. Do not
infer that private or older development histories are publicly reachable. Review
the actual intended public refs if a history audit is requested; do not rewrite
history or alter remote assets as a side effect of changing these rules.

## Rules and implementation locations

- `AGENTS.md`: aircraft contributor rules.
- The workspace's parent `AGENTS.md`: shared development/release rules.
- The private producer's `AGENTS.md`: native source and local handoff rules.
- `Build/package.py`: validates internal source/provenance, then writes only the
  runtime files under `AH-6L/` and verifies exact archive membership and hashes.
- `Build/trial.py`, `package_trial`: approval-gated entry point that calls that
  packager; flight approval alone does not enforce confidentiality.
- `Build/assemble.py` and `Build/native_bundle.py`: internal bundle/source
  validation and staging. Internal source retention is not public distribution.
- `Doc/TrialWorkflow.md` and `Doc/GitHubReleases.md`: current runtime-only workflow.

The archive membership checks enforce confidentiality, not licence clearance.
Neither a successful package command nor hash verification grants distribution
rights, flight approval or permission to upload.
