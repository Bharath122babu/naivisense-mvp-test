import React from 'react';
import { ScrollView, StyleSheet, Text, View } from 'react-native';
import { borders, colors, fontFamily, radius, space, typography, typographyStyles } from '../../theme/tokens';

export interface AIMarkdownProps {
  content: string;
  isUser?: boolean;
}

interface TableData {
  headers: string[];
  rows: string[][];
}

/**
 * Lightweight, safe, mobile-responsive Markdown parser and renderer.
 * Zero external markdown dependencies; strictly avoids horizontal clipping.
 */
export function AIMarkdown({ content, isUser = false }: AIMarkdownProps) {
  if (!content) return null;

  const blocks = parseMarkdownBlocks(content);

  return (
    <View style={localStyles.container}>
      {blocks.map((block, idx) => {
        switch (block.type) {
          case 'heading':
            return (
              <Text
                key={idx}
                selectable
                style={[
                  localStyles.heading,
                  block.level === 1 && localStyles.h1,
                  block.level === 2 && localStyles.h2,
                  block.level >= 3 && localStyles.h3,
                  isUser && localStyles.userText,
                ]}
              >
                {renderInlineFormatted(block.text, isUser)}
              </Text>
            );

          case 'bullet_list':
            return (
              <View key={idx} style={localStyles.listContainer}>
                {block.items.map((item, itemIdx) => (
                  <View key={itemIdx} style={localStyles.listItemRow}>
                    <Text style={[localStyles.bulletMarker, isUser && localStyles.userText]}>•</Text>
                    <Text selectable style={[localStyles.listItemText, isUser && localStyles.userText]}>
                      {renderInlineFormatted(item, isUser)}
                    </Text>
                  </View>
                ))}
              </View>
            );

          case 'ordered_list':
            return (
              <View key={idx} style={localStyles.listContainer}>
                {block.items.map((item, itemIdx) => (
                  <View key={itemIdx} style={localStyles.listItemRow}>
                    <Text style={[localStyles.orderedMarker, isUser && localStyles.userText]}>
                      {itemIdx + 1}.
                    </Text>
                    <Text selectable style={[localStyles.listItemText, isUser && localStyles.userText]}>
                      {renderInlineFormatted(item, isUser)}
                    </Text>
                  </View>
                ))}
              </View>
            );

          case 'blockquote':
            return (
              <View key={idx} style={localStyles.blockquote}>
                <Text selectable style={localStyles.blockquoteText}>
                  {renderInlineFormatted(block.text, isUser)}
                </Text>
              </View>
            );

          case 'table':
            return <MarkdownTable key={idx} data={block.data} isUser={isUser} />;

          case 'paragraph':
          default:
            return (
              <Text
                key={idx}
                selectable
                style={[localStyles.paragraph, isUser && localStyles.userText]}
              >
                {renderInlineFormatted(block.text, isUser)}
              </Text>
            );
        }
      })}
    </View>
  );
}

function MarkdownTable({ data, isUser }: { data: TableData; isUser?: boolean }) {
  if (!data.headers.length && !data.rows.length) return null;

  return (
    <ScrollView horizontal showsHorizontalScrollIndicator contentContainerStyle={localStyles.tableScroll}>
      <View style={localStyles.table}>
        {data.headers.length > 0 && (
          <View style={[localStyles.tableRow, localStyles.tableHeaderRow]}>
            {data.headers.map((h, i) => (
              <View key={i} style={[localStyles.tableCell, localStyles.tableHeaderCell]}>
                <Text style={localStyles.tableHeaderText}>{renderInlineFormatted(h, isUser)}</Text>
              </View>
            ))}
          </View>
        )}
        {data.rows.map((row, rIdx) => (
          <View
            key={rIdx}
            style={[
              localStyles.tableRow,
              rIdx % 2 === 1 && localStyles.tableRowAlt,
              rIdx === data.rows.length - 1 && localStyles.tableRowLast,
            ]}
          >
            {row.map((cell, cIdx) => (
              <View key={cIdx} style={localStyles.tableCell}>
                <Text style={localStyles.tableCellText}>{renderInlineFormatted(cell, isUser)}</Text>
              </View>
            ))}
          </View>
        ))}
      </View>
    </ScrollView>
  );
}

type ParsedBlock =
  | { type: 'heading'; level: number; text: string }
  | { type: 'paragraph'; text: string }
  | { type: 'bullet_list'; items: string[] }
  | { type: 'ordered_list'; items: string[] }
  | { type: 'blockquote'; text: string }
  | { type: 'table'; data: TableData };

function parseMarkdownBlocks(raw: string): ParsedBlock[] {
  const lines = raw.replace(/\r\n/g, '\n').split('\n');
  const blocks: ParsedBlock[] = [];
  let i = 0;

  while (i < lines.length) {
    const line = lines[i]!;
    const trimmed = line.trim();

    if (!trimmed) {
      i++;
      continue;
    }

    // Heading: # H1, ## H2, ### H3
    const headingMatch = trimmed.match(/^(#{1,6})\s+(.*)$/);
    if (headingMatch) {
      blocks.push({
        type: 'heading',
        level: headingMatch[1]!.length,
        text: headingMatch[2]!.trim(),
      });
      i++;
      continue;
    }

    // Blockquote: > text
    if (trimmed.startsWith('>')) {
      const quoteLines: string[] = [];
      while (i < lines.length && lines[i]!.trim().startsWith('>')) {
        quoteLines.push(lines[i]!.trim().replace(/^>\s?/, ''));
        i++;
      }
      blocks.push({
        type: 'blockquote',
        text: quoteLines.join('\n'),
      });
      continue;
    }

    // Table: | col 1 | col 2 |
    if (trimmed.startsWith('|') && trimmed.endsWith('|') && trimmed.includes('|')) {
      const tableLines: string[] = [];
      while (i < lines.length && lines[i]!.trim().startsWith('|') && lines[i]!.trim().endsWith('|')) {
        tableLines.push(lines[i]!.trim());
        i++;
      }
      const parsedTable = parseTableLines(tableLines);
      if (parsedTable) {
        blocks.push({ type: 'table', data: parsedTable });
        continue;
      }
    }

    // Bullet List: - item or * item
    if (trimmed.match(/^[-*]\s+/)) {
      const items: string[] = [];
      while (i < lines.length && lines[i]!.trim().match(/^[-*]\s+/)) {
        items.push(lines[i]!.trim().replace(/^[-*]\s+/, ''));
        i++;
      }
      blocks.push({ type: 'bullet_list', items });
      continue;
    }

    // Ordered List: 1. item
    if (trimmed.match(/^\d+\.\s+/)) {
      const items: string[] = [];
      while (i < lines.length && lines[i]!.trim().match(/^\d+\.\s+/)) {
        items.push(lines[i]!.trim().replace(/^\d+\.\s+/, ''));
        i++;
      }
      blocks.push({ type: 'ordered_list', items });
      continue;
    }

    // Regular paragraph
    const paragraphLines: string[] = [];
    while (
      i < lines.length &&
      lines[i]!.trim() &&
      !lines[i]!.trim().startsWith('#') &&
      !lines[i]!.trim().startsWith('>') &&
      !lines[i]!.trim().match(/^[-*]\s+/) &&
      !lines[i]!.trim().match(/^\d+\.\s+/) &&
      !(lines[i]!.trim().startsWith('|') && lines[i]!.trim().endsWith('|'))
    ) {
      paragraphLines.push(lines[i]!.trim());
      i++;
    }

    if (paragraphLines.length > 0) {
      blocks.push({
        type: 'paragraph',
        text: paragraphLines.join(' '),
      });
    }
  }

  return blocks;
}

function parseTableLines(lines: string[]): TableData | null {
  if (lines.length < 2) return null;
  const splitRow = (row: string) =>
    row
      .slice(1, -1)
      .split('|')
      .map((c) => c.trim());

  const headers = splitRow(lines[0]!);
  const second = splitRow(lines[1]!);
  const isSeparator = second.every((c) => /^:?-+:?$/.test(c));

  const startRow = isSeparator ? 2 : 1;
  const rows: string[][] = [];

  for (let r = startRow; r < lines.length; r++) {
    const rowCells = splitRow(lines[r]!);
    rows.push(rowCells);
  }

  return { headers, rows };
}

function renderInlineFormatted(raw: string, isUser = false): React.ReactNode {
  if (!raw) return null;

  const tokens = raw.split(/(\*\*[^*]+\*\*|`[^`]+`|\*[^*]+\*)/g);

  return tokens.map((part, index) => {
    if (!part) return null;

    if (part.startsWith('**') && part.endsWith('**') && part.length >= 4) {
      return (
        <Text key={index} style={[localStyles.bold, isUser && localStyles.userText]}>
          {part.slice(2, -2)}
        </Text>
      );
    }

    if (part.startsWith('`') && part.endsWith('`') && part.length >= 2) {
      return (
        <Text key={index} style={[localStyles.inlineCode, isUser && localStyles.userCode]}>
          {part.slice(1, -1)}
        </Text>
      );
    }

    if (part.startsWith('*') && part.endsWith('*') && part.length >= 2) {
      return (
        <Text key={index} style={[localStyles.italic, isUser && localStyles.userText]}>
          {part.slice(1, -1)}
        </Text>
      );
    }

    return part;
  });
}

const localStyles = StyleSheet.create({
  container: {
    gap: space.sm,
  },
  paragraph: {
    ...typographyStyles.body,
    color: colors.textPrimary,
    lineHeight: typography.lineHeight.body,
  },
  userText: {
    color: colors.textPrimary,
  },
  heading: {
    ...typographyStyles.cardTitle,
    color: colors.primary,
    marginTop: space.xs,
  },
  h1: {
    fontSize: typography.size.titleLg,
    fontWeight: typography.weight.bold,
  },
  h2: {
    fontSize: typography.size.titleMd,
    fontWeight: typography.weight.semibold,
  },
  h3: {
    fontSize: typography.size.body,
    fontWeight: typography.weight.semibold,
  },
  bold: {
    fontWeight: typography.weight.bold,
    color: colors.primary,
  },
  italic: {
    fontStyle: 'italic',
  },
  inlineCode: {
    fontFamily: fontFamily.mono,
    fontSize: typography.size.small,
    backgroundColor: colors.surfaceMuted,
    color: colors.accentDeep,
    paddingHorizontal: 4,
    borderRadius: radius.xs,
  },
  userCode: {
    backgroundColor: colors.primaryBorder,
    color: colors.primaryDeep,
  },
  listContainer: {
    gap: space.xs,
    marginVertical: 2,
  },
  listItemRow: {
    flexDirection: 'row',
    alignItems: 'flex-start',
    gap: space.xs,
  },
  bulletMarker: {
    ...typographyStyles.body,
    color: colors.accent,
    fontWeight: typography.weight.bold,
    lineHeight: typography.lineHeight.body,
  },
  orderedMarker: {
    ...typographyStyles.caption,
    color: colors.accent,
    fontWeight: typography.weight.semibold,
    lineHeight: typography.lineHeight.body,
    minWidth: 16,
  },
  listItemText: {
    ...typographyStyles.body,
    color: colors.textPrimary,
    flex: 1,
    lineHeight: typography.lineHeight.body,
  },
  blockquote: {
    backgroundColor: colors.surfaceMuted,
    borderLeftWidth: 3,
    borderLeftColor: colors.accent,
    paddingHorizontal: space.sm,
    paddingVertical: space.xs,
    borderRadius: radius.xs,
    marginVertical: space.xs,
  },
  blockquoteText: {
    ...typographyStyles.bodySecondary,
    fontStyle: 'italic',
  },
  tableScroll: {
    paddingVertical: space.xs,
  },
  table: {
    borderWidth: borders.thin,
    borderColor: colors.border,
    borderRadius: radius.sm,
    overflow: 'hidden',
  },
  tableRow: {
    flexDirection: 'row',
    borderBottomWidth: borders.thin,
    borderBottomColor: colors.border,
  },
  tableHeaderRow: {
    backgroundColor: colors.surfaceMuted,
  },
  tableRowAlt: {
    backgroundColor: colors.surfaceSoftTeal,
  },
  tableRowLast: {
    borderBottomWidth: 0,
  },
  tableCell: {
    paddingHorizontal: space.sm,
    paddingVertical: space.xs,
    minWidth: 100,
    justifyContent: 'center',
  },
  tableHeaderCell: {
    borderBottomWidth: borders.thin,
    borderBottomColor: colors.border,
  },
  tableHeaderText: {
    ...typographyStyles.label,
    color: colors.primary,
    fontSize: typography.size.tiny,
  },
  tableCellText: {
    ...typographyStyles.body,
    fontSize: typography.size.small,
    color: colors.textPrimary,
  },
});
