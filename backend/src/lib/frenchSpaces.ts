/**
 * French typography on a French page: a non-breaking space before « : ; ? ! %
 * » and after «, in the words only (never inside a tag, a script or a
 * style), so that no mark falls alone at the start of a line. The texts keep
 * plain spaces in the sources (routes/legal.ts, lib/landingCopy.ts); the app's
 * copy follows the same rule.
 */
export function frenchSpaces(html: string): string {
  return html
    .split(/(<script[\s\S]*?<\/script>|<style[\s\S]*?<\/style>|<[^>]*>)/)
    .map((part, i) => (i % 2 === 1 ? part : part.replace(/(^|[^\s]) ([:;?!%»])/g, '$1\u00A0$2').replace(/« /g, '«\u00A0')))
    .join('');
}
