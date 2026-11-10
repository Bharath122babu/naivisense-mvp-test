import React, { useState } from 'react';
import { Text } from 'react-native';
import { recordId, prettyDate } from '../data/domain';
import { useRemote } from '../hooks/useRemote';
import { Empty, Input, LoadState, Panel, RecordRow, SectionHeading, Tag, styles } from './Ui';

type ServerRow = Record<string, unknown>;
const readable = (value: unknown): string => {
  if (value === null || value === undefined) return '';
  if (typeof value === 'string' || typeof value === 'number' || typeof value === 'boolean') return String(value);
  if (value && typeof value === 'object' && 'name' in value) return String((value as { name: unknown }).name ?? '');
  return '';
};
export function displayField(row: ServerRow, ...keys: string[]): string {
  for (const key of keys) { const value = readable(row[key]); if (value) return value; }
  return '';
}
export function ResourceList({ title, loader, titleKeys = ['title','name','type','category'],
  descriptionKeys = ['description','notes','message','status'], dateKey = 'created_at', statusKey = 'status',
  onSelect }: { title: string; loader: () => Promise<ServerRow[]>; titleKeys?: string[];
  descriptionKeys?: string[]; dateKey?: string; statusKey?: string; onSelect?: (item: ServerRow) => void }) {
  const list = useRemote(loader, []);
  const [query, setQuery] = useState('');
  const filtered = (list.data ?? []).filter(row => [titleKeys, descriptionKeys].flatMap(keys=>keys.map(k=>readable(row[k])))
    .some(v => v.toLocaleLowerCase().includes(query.trim().toLocaleLowerCase())));
  return <><SectionHeading count={list.data?.length}>{title}</SectionHeading>
    <Input label={`Search ${title.toLowerCase()}`} value={query} onChange={setQuery}/>
    <LoadState loading={list.loading} error={list.error} retry={()=>void list.reload()}>
      {filtered.length ? filtered.map((row, i) => <Panel key={recordId(row) || String(i)} style={{paddingVertical:4}}>
        <RecordRow title={displayField(row, ...titleKeys) || 'Record'}
          description={[displayField(row, ...descriptionKeys), dateKey && row[dateKey] ? prettyDate(String(row[dateKey])) : '']
            .filter(Boolean).join(' · ')}
          right={statusKey ? displayField(row, statusKey) : undefined}
          onPress={onSelect ? () => onSelect(row) : undefined}/>
      </Panel>) : <Empty title="No records available" detail={query ? 'Try a different search.' : 'Your centre has no records available here.'}/>}
    </LoadState>
  </>;
}
