import { describe, expect, it } from 'vitest';
import { moneyInput } from '../src/lib/money';
import { formToGroups, groupRule, groupsToForm, itemSummary, optionsText, type GroupForm } from '../src/lib/options';
import type { OptionGroup } from '../src/lib/types';

const size: GroupForm = {
  id: 'size', name: ' Size ', required: true, maxChoices: '1',
  options: [{ id: '10', name: '10-inch', price: '' }, { id: '14', name: '14-inch', price: '5' }],
};
const extras: GroupForm = {
  id: 'extras', name: 'Extras', required: false, maxChoices: '2',
  options: [{ id: 'b', name: 'Burrata', price: '3.50' }, { id: 'c', name: 'Chili oil', price: '0.50' }],
};

describe('menu item options', () => {
  it('turns the editor form into stored groups and back', () => {
    const result = formToGroups([size, extras]);
    expect(result).toEqual({
      groups: [
        { id: 'size', name: 'Size', minChoices: 1, maxChoices: 1, options: [{ id: '10', name: '10-inch', price: 0 }, { id: '14', name: '14-inch', price: 500 }] },
        { id: 'extras', name: 'Extras', minChoices: 0, maxChoices: 2, options: [{ id: 'b', name: 'Burrata', price: 350 }, { id: 'c', name: 'Chili oil', price: 50 }] },
      ],
    });
    if (!('groups' in result)) return;
    const form = groupsToForm(result.groups, moneyInput);
    expect(form[0].options[0].price).toBe('');
    expect(form[0].options[1].price).toBe('5.00');
    expect(form[1].required).toBe(false);
    expect(groupsToForm(undefined, moneyInput)).toEqual([]);
  });

  it('refuses groups the app could not offer', () => {
    expect(formToGroups([{ ...size, name: '' }])).toHaveProperty('error');
    expect(formToGroups([size, { ...extras, name: 'size' }])).toHaveProperty('error');
    expect(formToGroups([{ ...size, options: [] }])).toHaveProperty('error');
    expect(formToGroups([{ ...size, maxChoices: '0' }])).toHaveProperty('error');
    expect(formToGroups([{ ...size, maxChoices: '3' }])).toHaveProperty('error'); // more than the options
    expect(formToGroups([{ ...extras, options: [{ id: 'x', name: 'A', price: '' }, { id: 'y', name: 'a', price: '' }] }])).toHaveProperty('error');
    expect(formToGroups([{ ...extras, options: [{ id: 'x', name: 'A', price: '-1' }] }])).toHaveProperty('error');
    expect(formToGroups([])).toEqual({ groups: [] });
  });

  it('describes group rules like the app', () => {
    const group = (minChoices: number, maxChoices: number): OptionGroup => ({ id: 'g', name: 'G', minChoices, maxChoices, options: [] });
    expect(groupRule(group(1, 1))).toBe('Required · Choose 1');
    expect(groupRule(group(0, 3))).toBe('Optional · Up to 3');
    expect(groupRule(group(0, 1))).toBe('Optional · Choose 1');
    expect(groupRule(group(1, 2))).toBe('Required · Choose 1–2');
  });

  it('reads order lines with their options', () => {
    const line = { menuItemID: 'p', name: 'Margherita', unitPrice: 1999, quantity: 2, options: [{ group: 'Size', name: '14-inch', price: 500 }] };
    expect(optionsText(line)).toBe('14-inch');
    expect(itemSummary(line)).toBe('2× Margherita (14-inch)');
    expect(itemSummary({ menuItemID: 'c', name: 'Cola', unitPrice: 199, quantity: 1 })).toBe('1× Cola');
  });
});
