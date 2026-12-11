# Khushi Chordiya · Portfolio

A local portfolio built from Khushi's supplied one-page résumé. The current design uses a pure-black background, clean Early Sans typography, staggered text reveals, and detailed vector project artwork.

## Open locally

Run `npm install` once, then `npm run dev`. Open the local address printed in the terminal (normally http://127.0.0.1:5173).

`npm run build` creates the production files in `dist`. `npm run preview` previews that build on this computer. Nothing is deployed or hosted externally. The server binds only to the loopback address.

## Features

- Pure-black background with the liquid intro, cursor trails, click ripples, and press-and-hold color effect.
- Early Sans Variable for headings and body text; Geist Mono for labels. The previous decorative font is not used anywhere. Headings reveal letter by letter; supporting text reveals word by word, with subtle hover movement.
- Responsive navigation and layout, project detail dialogs, résumé download, email copy, phone and social links.
- Motion pause/resume control, system reduced-motion support, and keyboard-accessible dialogs.
- Two custom 1920 × 1200 SVG thumbnails, sharp at any display resolution: a detailed GenUI interface concept and a circuit-board communication illustration.
- All runtime assets are local. There are no analytics, trackers, external APIs, hosted font requests, or contact-form services.

## Content

The résumé is copied to `public/Khushi-Chordiya-Resume.pdf`. All education, scores, internships, skills, languages, responsibilities, achievements, and project details are represented on the page or in project dialogs.

Project previews are custom illustrations, not screenshots of the actual projects. The GenUI preview explicitly labels its numbers as sample data. Project links lead to the provided GitHub profile because the résumé does not give individual repository or live-demo URLs.

Edit text and layout in `index.html`, project details in `src/main.js`, styling in `src/style.css`, and text animations in `src/main.js`. Project artwork is in `public/projects/`.

See `REFERENCE-NOTES.md` for reference sources and local asset details.
