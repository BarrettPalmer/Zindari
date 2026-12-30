// Reports changes of source files, once for a group of changes that belong together.
import { watch } from "node:fs";

const IGNORED = /(^|[\\/])(\.build|\.git|dist|node_modules|test-results|\.claude)([\\/]|$)/;
const SOURCE = /\.(swift|js|css|html|h|modulemap)$/;

export const isSource = (path) => SOURCE.test(path) && !IGNORED.test(path);

export function watchSources(folders, onChange, delay = 100) {
  let timer;
  const watchers = folders.map((folder) => watch(folder, { recursive: true }, (_, path) => {
    if (path === null || !isSource(path)) return;
    clearTimeout(timer);
    timer = setTimeout(onChange, delay);
  }));
  return {
    close() {
      clearTimeout(timer);
      for (const watcher of watchers) watcher.close();
    },
  };
}
