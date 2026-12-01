// 呼び出し元から { "name": "..." } を受け取り、挨拶を返すだけの関数
export const handler = async (event) => {
  console.log("received event:", JSON.stringify(event)); // 実行ログ（LogType: Tail で呼び出し元に返る）
  const name = event?.name || "World";
  return { message: `Hello, ${name}!`, node: process.version, at: new Date().toISOString() };
};
