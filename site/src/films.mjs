import sunrise from '../films/tequila_sunrise.json' with { type: 'json' };
import negroni from '../films/negroni.json' with { type: 'json' };
import margarita from '../films/margarita.json' with { type: 'json' };

// Millisecond cues exported alongside the frames by atelier-films.
export const films = { tequila_sunrise: sunrise, negroni, margarita };
export const filmFiles = Object.keys(films).flatMap(id => ['.mp4', '.webp', '-start.webp'].map(suffix => `films/${id}${suffix}`));
export const filmWords = ['播放', '暂停', '查看配方', '看调酒',
  ...Object.values(films).flat().map(cue => cue.label).filter(Boolean)];
