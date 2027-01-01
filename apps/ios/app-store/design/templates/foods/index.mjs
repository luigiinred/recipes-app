import { bakery } from './bakery.mjs';
import { dishes } from './dishes.mjs';
import { fruit } from './fruit.mjs';
import { pantry } from './pantry.mjs';
import { produce } from './produce.mjs';
import { street } from './street.mjs';

/** Every food the app draws: the paper it lies on and its pieces, back to front. */
export const foods = Object.fromEntries(Object.entries({ ...produce, ...fruit, ...dishes, ...street, ...bakery, ...pantry }).sort(([a], [b]) => (a < b ? -1 : 1)));
