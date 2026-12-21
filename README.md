# Mainframe phone view: built files

This branch is written by CI on every push to Mainframe's main branch. Don't edit it by hand.

- `site/` is the built phone view that the VPS serves at https://mainframe.mcmxcvi.co.uk.
- `deploy/` sets up the VPS once (nginx on a localhost port behind the Cloudflare tunnel, plus a timer that installs each new build).

One-off setup, on the VPS:

```bash
curl -fsSLO https://raw.githubusercontent.com/MCMXCVI-2/reminder-installer/phone-site/deploy/setup.sh
sudo bash setup.sh
```
