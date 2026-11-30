/** Grid.onItemDrop 的 insertIndex 是移除拖拽项之后的插入位置。 */
export function relocateItem<T>(source: T[], from: number, insertIndex: number): T[] {
  const next: T[] = []
  for (let i = 0; i < source.length; i++) {
    next.push(source[i])
  }
  if (from < 0 || from >= next.length || insertIndex < 0 || from === insertIndex) {
    return next
  }
  const removed = next.splice(from, 1)
  if (removed.length === 0) {
    return next
  }
  let at = insertIndex
  if (at > next.length) {
    at = next.length
  }
  next.splice(at, 0, removed[0])
  return next
}
