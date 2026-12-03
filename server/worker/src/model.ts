// Server-owned provider, model and bounded cost policy.
export const MODEL = 'gpt-6.1-terra';
export const MAX_INPUT_TOKENS = 8000;
export const MAX_OUTPUT_TOKENS = 4000;
// 8k input at the maximum 30m cache-write rate ($1.25/M), 4k output ($5/M), plus margin.
export const MAX_CALL_MICRO_USD = 32000;
// Conservative estimate: cache reads/uncached input may cost less; never undercount cache writes.
export const tokenCost = (input: number, output: number) => Math.ceil(input * 1.25 + output * 5);
