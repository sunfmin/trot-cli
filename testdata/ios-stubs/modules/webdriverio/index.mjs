// WebdriverIO attached to the counter, for the tests: the elements its script
// finds, and what tapping them does.
export const attach = async ({ sessionId }) => {
  if (sessionId !== 'stub') throw new Error(`no session ${sessionId}`);
  let count = 0;
  return {
    takeScreenshot: async () => '',
    $: (selector) => ({
      getText: async () => (selector === '~price' ? 'A mug is $10' : String(count)),
      click: async () => { count = selector === '~add' ? count + 1 : 0; },
    }),
  };
};
