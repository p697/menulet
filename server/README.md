# Bottle recognition service

The iOS app uses Apple App Attest to authenticate optional cloud recognition requests. A Cloudflare Worker verifies assertions, rate limits and budgets before a private container calls the configured model. Cloudflare Access protects the admin interface. All security checks also apply to independent deployments.

From `server/worker/`, run:

```sh
npm ci
npm run typecheck
npm test
npm run test:dashboard
npm run dry-run
```

The checked-in Wrangler configuration provides local bindings for development. Tests use synthetic credentials and mocked upstream responses. The empty Access audience fails closed. To deploy to your own environment, prepare an ignored sibling `wrangler.production.jsonc` with your account, routes, Apple team and bundle ID, Access issuer and audience, admin address and email binding restrictions. Configure the same hostnames in the request router, admin origin checks and client. Provide the required Worker secrets through the deployment environment. Run `npm run deploy` only for an environment you operate. Keep the Durable Object binding names and migration history when upgrading an existing installation.
