import assert from 'node:assert/strict';

// Read the whole grid in one browser call per layout. Per-card Playwright calls
// made these tests time out on CI as the catalogue grew.
export async function expectCardRows(cards, columns, sections, layout) {
  const boxes = await cards.evaluateAll((elements, selectors) => elements.map((card, index) => {
    const {left, right, top, bottom, height} = card.getBoundingClientRect();
    const sectionTops = selectors.map(selector => {
      const section = card.querySelector(selector);
      if (!section?.getClientRects().length) {
        throw new Error(`Missing or hidden ${selector} in card ${index + 1}`);
      }
      return section.getBoundingClientRect().top;
    });
    return {left, right, top, bottom, height, sectionTops};
  }), sections);

  assert.ok(boxes.length > 1, `Expected multiple cards at ${layout}`);
  for (let index = 0; index < boxes.length; index += columns) {
    const first = boxes[index];
    const row = `row ${index / columns + 1} at ${layout}`;
    for (let i = index + 1; i < Math.min(index + columns, boxes.length); i++) {
      const card = boxes[i];
      assert.ok(card.left >= boxes[i - 1].right, `Overlapping cards in ${row}`);
      assert.ok(Math.abs(card.height - first.height) < 1, `Unequal card heights in ${row}`);
      sections.forEach((section, j) => {
        assert.ok(Math.abs(card.sectionTops[j] - first.sectionTops[j]) < 1, `Misaligned ${section} in ${row}`);
      });
    }
    const next = boxes[index + columns];
    if (next) assert.ok(next.top >= first.bottom, `Expected a new row after ${row}`);
  }
}
