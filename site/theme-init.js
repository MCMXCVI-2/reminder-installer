// Match the phone's light/dark setting before the first paint (a file, not inline, so the page can forbid inline scripts).
if (matchMedia("(prefers-color-scheme: dark)").matches) document.documentElement.classList.add("dark");
