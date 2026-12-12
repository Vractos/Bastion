# Website

Bastion's website: a home page and a privacy page. It is plain HTML, CSS and JavaScript,
with no build step and no dependencies.

| File | What it is |
|---|---|
| `index.html` | The home page. |
| `privacy.html` | What Bastion sends, what stays on the Mac, and what the website collects. |
| `styles.css` | Every style. The colours are the app's palette; dark mode follows the system. |
| `main.js` | The moving parts of the home page: the hero's focus session and the browsers it tries, the arch of browser logos, the waiting-change demo, the Copy button and the closing mark's door lighting up. |
| `analytics.js` | PostHog for the marketing site: cookieless page views and a few click events. Locally it is a no-op until the project API key is injected at publish time. |
| `favicon.svg` | The mark, in both appearances. |
| `og.jpg` | The picture shown when a page is shared (1200 × 630). Keep it a JPEG well under 300 KB, or WhatsApp may show a small cropped thumbnail or no picture. |
| `icons/` | Logos of the sites and browsers the page names. Sources and licences are in its README. |

## Previewing

Open `index.html` in a browser, or serve the folder:

```sh
python3 -m http.server --directory website 8000
```

The Copy button needs `localhost` or HTTPS for clipboard access. On a `file://` page it
selects the command instead.

## Publishing

`.github/workflows/pages.yml` publishes this folder to GitHub Pages whenever a push to `main`
changes it. It can also be started by hand from the Actions tab. This README is not
published; `icons/README.md` is, because it holds the logos' licences. The custom domain is
set in the repository's Settings > Pages, with a CNAME record that points to the Pages host.

For analytics, set these repository secrets (Settings → Secrets and variables → Actions):

- `POSTHOG_PROJECT_API_KEY` — Project settings → Project API key (`phc_…`).
- `POSTHOG_API_HOST` — the project's ingestion host from PostHog (US Cloud:
  `https://us.i.posthog.com`; EU Cloud: `https://eu.i.posthog.com`).

The workflow writes those values into `analytics.js` before upload. Without them, the site
still publishes and analytics stays off.

Because the site uses cookieless tracking, also turn on **Cookieless tracking** under
PostHog → Settings → Web analytics. Without that project setting, PostHog discards the
events.

## Keeping it true

- The page states facts about the app: the 24-hour cooldown, the browsers Bastion reads, the
  requirements and what is sent over the network. When one of them changes in the app or
  the README, change the page too. `main.js` carries a "Must match" comment where it holds
  a value from the Swift code.
- Use the neutral sample domains (youtube.com, x.com, reddit.com, example.org), as
  everywhere else in the repository.
- With Reduce Motion on, every animation shows its finished state at once. Keep it that way
  for anything new.
