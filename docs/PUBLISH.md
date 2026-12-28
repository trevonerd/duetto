# Private GitHub publication

The intended destination is trevonerd/duetto with private visibility. Never upload the working directory or a personal Live Set. The handoff ZIP contains a SHA256SUMS file with the exact source inventory. From the freshly extracted Duetto directory, use Git and GitHub CLI with the repository owner's authorized account.

```sh
python3 scripts/publish.py
python3 scripts/publish.py --publish
```

The first invocation only checks the local inventory. The second explicitly requests publication. It verifies the current account and the private, empty destination, creates a temporary clean repository containing only the manifest files, and pushes a single initial main commit. It never force-pushes. If creation is forbidden, create an empty private repository named duetto under trevonerd with no starter files and enable the integration for it, then repeat. If the destination already contains work, stop and review it separately. The script does not add collaborators. GitHub Actions may consume private repository minutes.

For an existing clone, use ordinary reviewed Git branches instead of the initial publication script. The manifest is packaged only in the handoff ZIP. It detects accidental corruption, not a malicious replacement of the archive and manifest together.
