export const handler = async (event) => {
  const name = event?.name ?? "World";
  return { message: `Hello, ${name}!`, node: process.version, at: new Date().toISOString() };
};
