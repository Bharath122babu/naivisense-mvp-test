import React from 'react';
import { ActivityIndicator, Pressable, ScrollView, StyleSheet, Text, TextInput, View, type KeyboardTypeOptions, type TextStyle, type ViewStyle } from 'react-native';
import { SafeAreaView } from 'react-native-safe-area-context';
import { color, round, space } from '../theme/tokens';

export function Screen({ children, refreshControl, inset = true }: {
  children: React.ReactNode; refreshControl?: React.ReactElement; inset?: boolean;
}) {
  return <SafeAreaView style={styles.root} edges={inset ? ['top', 'left', 'right'] : ['left', 'right']}>
    <ScrollView contentContainerStyle={styles.scrollContent} keyboardShouldPersistTaps="handled" refreshControl={refreshControl}>
      {children}
    </ScrollView>
  </SafeAreaView>;
}
export function Heading({ eyebrow, title, description }: { eyebrow?: string; title: string; description?: string }) {
  return <View style={{ marginBottom: space.xl }}>
    {eyebrow ? <Text style={styles.eyebrow}>{eyebrow.toUpperCase()}</Text> : null}
    <Text accessibilityRole="header" style={styles.title}>{title}</Text>
    {description ? <Text style={[styles.body, { marginTop: 6 }]}>{description}</Text> : null}
  </View>;
}
export function SectionHeading({ children, count, style }: { children: React.ReactNode; count?: number; style?: ViewStyle }) {
  return <View style={[styles.sectionHeading, style]}>
    <Text accessibilityRole="header" style={styles.sectionTitle}>{children}</Text>
    {typeof count === 'number' ? <Text style={styles.count}>{count}</Text> : null}
  </View>;
}
export function Panel({ children, style }: { children: React.ReactNode; style?: ViewStyle }) {
  return <View style={[styles.panel, style]}>{children}</View>;
}
export function Labeled({ label, value, note }: { label: string; value: React.ReactNode; note?: string }) {
  return <View style={{ marginBottom: space.md }}>
    <Text style={styles.label}>{label}</Text>
    <Text style={styles.value}>{value || 'Not provided'}</Text>
    {note ? <Text style={styles.small}>{note}</Text> : null}
  </View>;
}
export function Tag({ children, tone = 'blue' }: { children: React.ReactNode; tone?: 'blue' | 'green' | 'red' | 'amber' }) {
  const bg = { blue: color.primaryPale, green: color.successPale, red: color.dangerPale, amber: color.warningPale }[tone];
  const fg = { blue: color.primary, green: color.accent, red: color.danger, amber: color.warning }[tone];
  return <View style={{ backgroundColor: bg, paddingHorizontal: 11, paddingVertical: 6, borderRadius: 100, alignSelf: 'flex-start' }}>
    <Text style={{ color: fg, fontSize: 11, fontWeight: '700' }}>{children}</Text>
  </View>;
}
export function Action({ label, onPress, busy, disabled, secondary, danger, compact }: {
  label: string; onPress: () => void; busy?: boolean; disabled?: boolean; secondary?: boolean; danger?: boolean; compact?: boolean;
}) {
  const inactive = disabled || busy;
  return <Pressable accessibilityRole="button" accessibilityState={{ disabled: inactive, busy: !!busy }}
    disabled={inactive} onPress={onPress}
    style={({ pressed }: { pressed:boolean }) => [styles.button, compact && { minHeight: 40, paddingHorizontal: 14 },
      secondary && styles.buttonSecondary, danger && styles.buttonDanger, inactive && { opacity: .52 }, pressed && { opacity: .72 }]}>
    {busy ? <ActivityIndicator color={secondary ? color.primary : '#FFF'} size="small"/> :
      <Text style={[styles.buttonText, secondary && { color: color.primary }]}>{label}</Text>}
  </Pressable>;
}
export function Input({ label, value, onChange, placeholder, secure, keyboardType, multiline, autoCapitalize = 'sentences', hint }: {
  label: string; value: string; onChange: (value: string) => void; placeholder?: string; secure?: boolean;
  keyboardType?: KeyboardTypeOptions; multiline?: boolean; autoCapitalize?: 'none' | 'sentences' | 'words' | 'characters'; hint?: string;
}) {
  return <View style={{ marginBottom: space.lg }}>
    <Text style={styles.fieldLabel}>{label}</Text>
    <TextInput accessibilityLabel={label} value={value} onChangeText={onChange} placeholder={placeholder}
      placeholderTextColor="#8898A8" secureTextEntry={secure} keyboardType={keyboardType}
      multiline={multiline} autoCapitalize={autoCapitalize} autoCorrect={!secure}
      style={[styles.input, multiline && { minHeight: 106, textAlignVertical: 'top' }]} />
    {hint ? <Text style={styles.small}>{hint}</Text> : null}
  </View>;
}
export function Empty({ title, detail }: { title: string; detail?: string }) {
  return <Panel style={{ alignItems: 'center', paddingVertical: 30 }}>
    <Text style={styles.emptyTitle}>{title}</Text>{detail ? <Text style={[styles.body, { textAlign: 'center', marginTop: 8 }]}>{detail}</Text> : null}
  </Panel>;
}
export function LoadState({ loading, error, retry, children }: {
  loading: boolean; error: string | null; retry: () => void; children: React.ReactNode;
}) {
  if (loading) return <View style={{ padding: 32, alignItems: 'center' }}><ActivityIndicator color={color.primary} /><Text style={styles.small}>Loading securely…</Text></View>;
  if (error) return <Panel><Tag tone="red">Could not load</Tag><Text style={[styles.body, { marginVertical: 16 }]}>{error}</Text>
    <Action label="Retry" onPress={retry} secondary /></Panel>;
  return <>{children}</>;
}
export function RecordRow({ title, description, right, onPress }: {
  title: string; description?: string; right?: string; onPress?: () => void;
}) {
  const inside = <View style={styles.row}>
    <View style={{ flex: 1, paddingRight: 8 }}><Text style={styles.rowTitle} numberOfLines={2}>{title || 'Unnamed'}</Text>
      {description ? <Text style={styles.small} numberOfLines={3}>{description}</Text> : null}</View>
    {right ? <Text style={{ color: color.primary, fontWeight: '600', maxWidth: 100 }}>{right}</Text> : null}
    {onPress ? <Text style={{ color: color.primary, fontSize: 20, marginLeft: 7 }}>›</Text> : null}
  </View>;
  return onPress ? <Pressable onPress={onPress} accessibilityRole="button">{inside}</Pressable> : inside;
}
export function InlineError({ message }: { message: string | null }) {
  return message ? <Text accessibilityRole="alert" style={{ color: color.danger, marginBottom: 12, lineHeight: 19 }}>{message}</Text> : null;
}
export const styles = StyleSheet.create({
  root: { flex: 1, backgroundColor: color.bg },
  scrollContent: { padding: space.xl, paddingBottom: 90, width: '100%', maxWidth: 920, alignSelf: 'center' },
  eyebrow: { color: color.accent, fontWeight: '800', fontSize: 11, letterSpacing: 1.2, marginBottom: 8 },
  title: { fontSize: 29, color: color.ink, fontWeight: '800', lineHeight: 34 },
  body: { color: color.muted, fontSize: 14, lineHeight: 22 },
  small: { color: color.muted, fontSize: 12, lineHeight: 18, marginTop: 3 },
  label: { fontSize: 11, color: color.muted, fontWeight: '700', marginBottom: 3, textTransform: 'uppercase', letterSpacing: .4 },
  value: { fontSize: 15, color: color.ink, lineHeight: 22 },
  sectionHeading: { flexDirection: 'row', alignItems: 'center', justifyContent: 'space-between', marginTop: 8, marginBottom: 12 },
  sectionTitle: { fontSize: 18, fontWeight: '800', color: color.ink },
  count: { color: color.primary, fontWeight: '700', fontSize: 13 },
  panel: { backgroundColor: color.surface, borderRadius: round.lg, borderColor: color.divider, borderWidth: 1, padding: space.lg, marginBottom: space.lg },
  button: { backgroundColor: color.primary, borderRadius: round.md, minHeight: 49, paddingHorizontal: 18, justifyContent: 'center', alignItems: 'center', marginTop: 7 },
  buttonSecondary: { backgroundColor: color.primaryPale, borderColor: '#C2D9EF', borderWidth: 1 },
  buttonDanger: { backgroundColor: color.danger },
  buttonText: { fontSize: 14, fontWeight: '700', color: '#FFFFFF' },
  fieldLabel: { color: color.ink, fontWeight: '700', fontSize: 13, marginBottom: 7 },
  input: { backgroundColor: '#FFFFFF', color: color.ink, fontSize: 15, minHeight: 50, borderWidth: 1, borderColor: '#CDD7E4', borderRadius: round.sm, padding: space.md },
  emptyTitle: { fontWeight: '700', fontSize: 16, color: color.ink },
  row: { paddingVertical: 16, flexDirection: 'row', alignItems: 'center', borderBottomColor: color.divider, borderBottomWidth: StyleSheet.hairlineWidth },
  rowTitle: { color: color.ink, fontSize: 15, fontWeight: '700', marginBottom: 3 },
});
