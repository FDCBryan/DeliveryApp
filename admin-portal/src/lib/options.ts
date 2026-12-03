// Menu item options (size, add-ons) and how order lines read in the store's view.
// The app checks choices against the same limits (MenuItem.chosenOptions in MenuOptions.swift).
import { parseMoney } from './money';
import type { OptionGroup, OrderItem } from './types';

export const MAX_GROUPS = 10;
export const MAX_OPTIONS = 20;

/** One group in the editor; prices are typed text until saved. */
export type GroupForm = {
  id: string;
  name: string;
  required: boolean;
  /** How many the customer may choose at most. */
  maxChoices: string;
  options: { id: string; name: string; price: string }[];
};

export function newOptionID(random = Math.random): string {
  return Math.floor(random() * 36 ** 6).toString(36).padStart(6, '0');
}

export function groupsToForm(groups: OptionGroup[] | undefined, formatPrice: (cents: number) => string): GroupForm[] {
  return (groups ?? []).map((group) => ({
    id: group.id,
    name: group.name,
    required: group.minChoices > 0,
    maxChoices: String(group.maxChoices),
    options: group.options.map((option) => ({ id: option.id, name: option.name, price: option.price ? formatPrice(option.price) : '' })),
  }));
}

/**
 * The groups to save, or a message saying what to fix. A required group asks for exactly
 * one choice when its maximum is 1, otherwise at least one.
 */
export function formToGroups(form: GroupForm[]): { groups: OptionGroup[] } | { error: string } {
  if (form.length > MAX_GROUPS) return { error: `An item can have at most ${MAX_GROUPS} option groups.` };
  const names = new Set<string>();
  const groups: OptionGroup[] = [];
  for (const group of form) {
    const name = group.name.trim();
    if (!name) return { error: 'Give every option group a name, e.g. Size or Add-ons.' };
    if (names.has(name.toLowerCase())) return { error: `There are two groups called ${name}.` };
    names.add(name.toLowerCase());
    if (group.options.length === 0) return { error: `${name}: add at least one option.` };
    if (group.options.length > MAX_OPTIONS) return { error: `${name}: at most ${MAX_OPTIONS} options.` };
    const max = Number(group.maxChoices);
    if (!Number.isInteger(max) || max < 1) return { error: `${name}: the most a customer can choose must be 1 or more.` };
    if (max > group.options.length) return { error: `${name}: the most a customer can choose is more than the options there are.` };
    const optionNames = new Set<string>();
    const options = [];
    for (const option of group.options) {
      const optionName = option.name.trim();
      if (!optionName) return { error: `${name}: give every option a name.` };
      if (optionNames.has(optionName.toLowerCase())) return { error: `${name}: ${optionName} is listed twice.` };
      optionNames.add(optionName.toLowerCase());
      const price = option.price.trim() === '' ? 0 : parseMoney(option.price);
      if (price === null) return { error: `${name}: ${optionName}'s extra price must be an amount like 20 or 15.50.` };
      options.push({ id: option.id, name: optionName, price });
    }
    groups.push({ id: group.id, name, minChoices: group.required ? 1 : 0, maxChoices: max, options });
  }
  return { groups };
}

/** e.g. "Required · Choose 1" or "Optional · Up to 3", as the app shows it. */
export function groupRule(group: OptionGroup): string {
  let rule: string;
  if (group.minChoices === group.maxChoices) rule = `Choose ${group.minChoices}`;
  else if (group.minChoices === 0) rule = group.maxChoices === 1 ? 'Choose 1' : `Up to ${group.maxChoices}`;
  else rule = `Choose ${group.minChoices}–${group.maxChoices}`;
  return `${group.minChoices > 0 ? 'Required' : 'Optional'} · ${rule}`;
}

/** "Large, Extra cheese", or '' without options. */
export function optionsText(item: OrderItem): string {
  return (item.options ?? []).map((option) => option.name).join(', ');
}

/** One line for tables: "2× Pizza (14-inch, Burrata)". */
export function itemSummary(item: OrderItem): string {
  const options = optionsText(item);
  return `${item.quantity}× ${item.name}${options ? ` (${options})` : ''}`;
}
