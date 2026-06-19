# GitHub Actions Next Step

The initial push used a GitHub CLI token without the `workflow` scope, so the repository was pushed without a live workflow file.

When we are ready, restore a CI workflow after refreshing the GitHub CLI token with workflow permissions:

```bash
gh auth refresh -h github.com -s workflow
```

Then add back a workflow that runs:

1. `npm ci`
2. `npm run build:api`
3. `npm run build:admin`

