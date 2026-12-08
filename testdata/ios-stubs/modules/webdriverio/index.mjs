// WebdriverIO attached to the counter, for the tests: the elements its script
// finds, and what tapping them does; with $TRUEFIT_FAULT no-element, what is
// tapped is not on the screen.
export const attach = async ({ sessionId }) => {
  if (sessionId !== 'stub') throw new Error(`no session ${sessionId}`);
  let count = 0;
  return {
    takeScreenshot: async () => '',
    $: (selector) => ({
      getText: async () => (selector === '~price' ? 'A mug is $10' : String(count)),
      click: async () => {
        if (process.env.TRUEFIT_FAULT === 'no-element') throw new Error(`Can't call click on element with selector "${selector}" because element wasn't found`);
        count = selector === '~add' ? count + 1 : 0;
      },
    }),
  };
};
