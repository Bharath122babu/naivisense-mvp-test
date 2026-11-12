import React, { useEffect, useState } from 'react';
import { Alert, Pressable, StyleSheet, Text, View } from 'react-native';
import { useRouter } from 'expo-router';
import { useAuth } from '../../src/auth/AuthProvider';
import { asMessage } from '../../src/api/client';
import { workflows } from '../../src/api/workflowRuntime';
import type { PaymentKind, PaymentStatus } from '../../src/api/workflows';
import { ALLOWED_MANUAL_TRANSITIONS } from '../../src/api/workflows';
import { data } from '../../src/data/repositories';
import type { Child, User } from '../../src/data/domain';
import { prettyDate, recordId } from '../../src/data/domain';
import { useRemote } from '../../src/hooks/useRemote';
import {
  Action,
  AppHeader,
  Empty,
  Heading,
  InlineError,
  Input,
  Labeled,
  LoadState,
  NoticeBanner,
  Panel,
  Screen,
  SectionHeading,
  Tag,
  styles,
} from '../../src/components/Ui';
import { color, radius, typography } from '../../src/theme/tokens';
import { Icon } from '../../src/components/Icons';
import { useSafeBack } from '../../src/navigation/back';

type Payment = Record<string, unknown>;
const kinds: { id: PaymentKind; label: string }[] = [
  { id: 'session_fee', label: 'Session fee' },
  { id: 'assessment_fee', label: 'Assessment fee' },
  { id: 'subscription', label: 'Subscription' },
  { id: 'other', label: 'Other' },
];
const states: PaymentStatus[] = ['pending', 'paid', 'failed', 'refunded'];
const idOf = (obj: unknown) => recordId(obj);

function PaymentRow({
  payment,
  canManage,
  onChanged,
}: {
  payment: Payment;
  canManage: boolean;
  onChanged: () => Promise<void>;
}) {
  const [busy, setBusy] = useState(false);
  const [error, setError] = useState<string | null>(null);
  const state = String(payment.status ?? '');
  const status = states.find((s) => s === state);
  const amount =
    typeof payment.amount_paise === 'number'
      ? `${payment.currency || 'INR'} ${(payment.amount_paise / 100).toFixed(2)}`
      : 'Unspecified amount';

  async function transition(next: PaymentStatus) {
    setBusy(true);
    setError(null);
    try {
      await workflows.reconcilePayment(idOf(payment), status!, next);
      await onChanged();
      Alert.alert('Ledger Reconciled', 'The manual status adjustment was registered by the server.');
    } catch (e) {
      setError(asMessage(e));
    } finally {
      setBusy(false);
    }
  }

  const tone = state === 'paid' ? 'green' : state === 'pending' ? 'amber' : state === 'failed' ? 'red' : 'blue';

  return (
    <Panel style={localStyles.paymentCard}>
      <View style={localStyles.cardHeader}>
        <View>
          <Text style={localStyles.amountText}>{amount}</Text>
          <Text style={localStyles.categoryText}>
            {String(payment.type ?? 'Session Fee').replace(/_/g, ' ').toUpperCase()}
          </Text>
        </View>
        <Tag tone={tone}>{status ? status.toUpperCase() : 'UNKNOWN'}</Tag>
      </View>

      <View style={localStyles.detailsGrid}>
        <Labeled label="Recorded Date" value={prettyDate(String(payment.created_at ?? ''))} />
        {payment.notes ? <Labeled label="Notes" value={String(payment.notes)} /> : null}
      </View>

      {canManage &&
        status &&
        ALLOWED_MANUAL_TRANSITIONS[status].map((next) => (
          <Action
            key={next}
            secondary
            compact
            busy={busy}
            label={`Record as ${next.toUpperCase()}`}
            onPress={() =>
              Alert.alert(
                `Manually Record "${next.toUpperCase()}"`,
                next === 'paid'
                  ? 'This is a manual ledger entry, NOT a payment gateway charge. Confirm funds were collected outside NaiviSense before marking paid.'
                  : next === 'refunded'
                  ? 'Confirm that a refund was already executed through bank transfer before recording here.'
                  : 'Adjust manual ledger status?',
                [
                  { text: 'Cancel', style: 'cancel' },
                  { text: 'Confirm Adjustment', onPress: () => void transition(next) },
                ]
              )
            }
          />
        ))}

      <InlineError message={error} />
    </Panel>
  );
}

function RecordPending({
  parents,
  children,
  onSaved,
}: {
  parents: User[];
  children: Child[];
  onSaved: () => Promise<void>;
}) {
  const [parentId, setParentId] = useState('');
  const [childId, setChildId] = useState('');
  const [amount, setAmount] = useState('');
  const [kind, setKind] = useState<PaymentKind>('session_fee');
  const [notes, setNotes] = useState('');
  const [busy, setBusy] = useState(false);
  const [error, setError] = useState<string | null>(null);

  const options = children.filter((child) =>
    typeof child.parent_id === 'string'
      ? child.parent_id === parentId
      : idOf(child.parent_id) === parentId
  );

  useEffect(() => {
    if (!options.some((child) => idOf(child) === childId)) setChildId('');
  }, [parentId, children, childId]);

  async function submit() {
    if (!parents.some((parent) => idOf(parent) === parentId)) {
      setError('Select a registered parent from your centre.');
      return;
    }
    if (childId && !options.some((child) => idOf(child) === childId)) {
      setError('The selected child is not linked to this parent.');
      return;
    }
    setBusy(true);
    setError(null);
    try {
      await workflows.createPendingPayment({
        parentId,
        childId: childId || undefined,
        amountRupees: amount,
        kind,
        notes,
      });
      await onSaved();
      setAmount('');
      setNotes('');
      setChildId('');
      Alert.alert(
        'Billing Record Created',
        'A pending billing entry was added to the centre ledger. No automatic card charges were initiated.'
      );
    } catch (e) {
      setError(asMessage(e));
    } finally {
      setBusy(false);
    }
  }

  return (
    <Panel style={localStyles.createCard}>
      <SectionHeading>Create Pending Billing Record</SectionHeading>
      <NoticeBanner
        tone="info"
        title="Ledger Entry Only"
        message="This records a scheduled billing obligation in the audit ledger. It does not initiate automated gateway card processing."
      />

      <Text style={styles.fieldLabel}>Select Parent (required)</Text>
      <View style={localStyles.chipGroup}>
        {parents.map((parent) => {
          const isSelected = parentId === idOf(parent);
          return (
            <Pressable
              key={idOf(parent)}
              accessibilityRole="radio"
              accessibilityState={{ checked: isSelected }}
              onPress={() => {
                setParentId(idOf(parent));
                setChildId('');
              }}
              style={[localStyles.chip, isSelected && localStyles.chipSelected]}
            >
              <Text style={[localStyles.chipText, isSelected && localStyles.chipTextSelected]}>
                {parent.name}
              </Text>
            </Pressable>
          );
        })}
      </View>

      <Text style={styles.fieldLabel}>Linked Child (optional)</Text>
      <View style={localStyles.chipGroup}>
        <Pressable
          accessibilityRole="radio"
          accessibilityState={{ checked: !childId }}
          onPress={() => setChildId('')}
          style={[localStyles.chip, !childId && localStyles.chipSelected]}
        >
          <Text style={[localStyles.chipText, !childId && localStyles.chipTextSelected]}>
            General Account (No Child)
          </Text>
        </Pressable>
        {options.map((child) => {
          const isSelected = childId === idOf(child);
          return (
            <Pressable
              key={idOf(child)}
              accessibilityRole="radio"
              accessibilityState={{ checked: isSelected }}
              onPress={() => setChildId(idOf(child))}
              style={[localStyles.chip, isSelected && localStyles.chipSelected]}
            >
              <Text style={[localStyles.chipText, isSelected && localStyles.chipTextSelected]}>
                {child.name}
              </Text>
            </Pressable>
          );
        })}
      </View>

      <Text style={styles.fieldLabel}>Billing Category</Text>
      <View style={localStyles.chipGroup}>
        {kinds.map((option) => {
          const isSelected = kind === option.id;
          return (
            <Pressable
              key={option.id}
              accessibilityRole="radio"
              accessibilityState={{ checked: isSelected }}
              onPress={() => setKind(option.id)}
              style={[localStyles.chip, isSelected && localStyles.chipSelected]}
            >
              <Text style={[localStyles.chipText, isSelected && localStyles.chipTextSelected]}>
                {option.label}
              </Text>
            </Pressable>
          );
        })}
      </View>

      <Input
        label="Amount (INR, exact decimal)"
        value={amount}
        onChange={setAmount}
        keyboardType="decimal-pad"
        placeholder="e.g. 1500.00"
      />

      <Input
        label="Clinical Billing Notes (optional)"
        value={notes}
        onChange={setNotes}
        multiline
        placeholder="Session batch, assessment fee reference, receipt number..."
      />

      <InlineError message={error} />

      <Action
        label="Register Billing Obligation"
        busy={busy}
        disabled={!parentId || !amount.trim()}
        onPress={() =>
          Alert.alert(
            'Confirm Ledger Entry',
            'Create a pending billing record for the selected family? This will not mark anything paid.',
            [
              { text: 'Back', style: 'cancel' },
              { text: 'Create Record', onPress: () => void submit() },
            ]
          )
        }
      />
    </Panel>
  );
}

export default function Payments() {
  const router = useRouter();
  const goBack = useSafeBack();
  const { state } = useAuth();
  const canManage = state.user?.role === 'center_head';
  const rows = useRemote(() => data.utility.payments(), [state.user?._id]);
  const parents = useRemote(
    () => (canManage ? data.users.staff('parent') : Promise.resolve([])),
    [state.user?._id, canManage]
  );
  const children = useRemote(
    () => (canManage ? data.children.list() : Promise.resolve([])),
    [state.user?._id, canManage]
  );

  return (
    <Screen>
      <AppHeader
        title="Centre Billing Ledger"
        subtitle={canManage ? 'Financial Administration' : 'Family Invoices & Statements'}
        onBack={goBack}
      />

      <Heading
        eyebrow="Financial Operations"
        title="Fee Ledger & Billing Statements"
        description="Pending, paid and refunded transactions recorded by the server. External receipts and bank reconciliations are audited."
      />

      {canManage && (
        <LoadState
          loading={parents.loading || children.loading}
          error={parents.error || children.error}
          retry={() => {
            void Promise.all([parents.reload(), children.reload()]);
          }}
        >
          <RecordPending
            parents={parents.data ?? []}
            children={children.data ?? []}
            onSaved={rows.reload}
          />
        </LoadState>
      )}

      <SectionHeading count={rows.data?.length}>Billing Transactions</SectionHeading>

      <LoadState loading={rows.loading} error={rows.error} retry={() => void rows.reload()}>
        {(rows.data ?? []).length ? (
          <View style={{ gap: 8 }}>
            {rows.data!.map((payment, index) => (
              <PaymentRow
                key={idOf(payment) || String(index)}
                payment={payment}
                canManage={canManage}
                onChanged={rows.reload}
              />
            ))}
          </View>
        ) : (
          <Empty
            title="No Billing Records"
            detail="There are no past or pending billing statements recorded on your account."
          />
        )}
      </LoadState>
    </Screen>
  );
}

const localStyles = StyleSheet.create({
  createCard: {
    padding: 16,
    gap: 12,
    marginBottom: 12,
  },
  chipGroup: {
    flexDirection: 'row',
    flexWrap: 'wrap',
    gap: 8,
    marginVertical: 4,
  },
  chip: {
    borderWidth: 1,
    borderColor: color.divider,
    backgroundColor: color.surface,
    borderRadius: radius.md,
    paddingHorizontal: 12,
    paddingVertical: 8,
    minHeight: 40,
    justifyContent: 'center',
    alignItems: 'center',
  },
  chipSelected: {
    borderColor: color.primary,
    backgroundColor: color.primaryPale,
  },
  chipText: {
    fontFamily: typography.font,
    fontSize: 12,
    fontWeight: '600',
    color: color.inkSecondary,
  },
  chipTextSelected: {
    color: color.primary,
    fontWeight: '700',
  },
  paymentCard: {
    padding: 16,
    gap: 10,
  },
  cardHeader: {
    flexDirection: 'row',
    justifyContent: 'space-between',
    alignItems: 'flex-start',
  },
  amountText: {
    fontFamily: typography.font,
    fontSize: 20,
    fontWeight: '800',
    color: color.ink,
  },
  categoryText: {
    fontFamily: typography.font,
    fontSize: 11,
    fontWeight: '600',
    color: color.inkMuted,
    marginTop: 2,
    letterSpacing: 0.5,
  },
  detailsGrid: {
    paddingTop: 8,
    borderTopWidth: 1,
    borderTopColor: color.divider,
    gap: 6,
  },
});
