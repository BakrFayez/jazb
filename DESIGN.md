# Design contract
Reference: ui-designer/references/designs/linear.app.md (read in full).
Atmosphere: precise, quiet, dark native desktop workspace. Layered luminance, fine translucent borders, sparse amber actions. User brand overrides reference indigo and Inter with Jazb amber and locally bundled Cairo Arabic.
Typography: Cairo variable, 13/14/16/20/24/32/48px, regular/medium/semibold; no Arabic letter spacing. Monospace numeric metadata.
Components: 6px controls, 8px cards, 12px featured panels, subtle 1px borders, visible focus, explicit disabled/loading states.
Layout: right sidebar 224px, main workspace maximum 1120px, 4/8/12/16/24/32 spacing, contained 16:9 hero, generous empty state.
Depth/motion: luminance over shadow, 180ms ease transitions, reduced motion respected.
No-go: stretched assets, noisy gradients, false data, runtime CDN fonts, low contrast captions.
Implementation checklist: semantic tokens; 8px rhythm; 6/8/12 radii; RTL navigation; keyboard focus; overflow at smaller windows; light tokens.
Probe skipped: no image.generate tool exposed locally; user provided final AI-generated branding assets. Real application screenshots will be captured at 1440x900.
