import React from 'react';
import { StyleSheet, Text, View } from 'react-native';
import { prettyDate } from '../../data/domain';
import { colors, space, typography, typographyStyles } from '../../theme/tokens';
import { StatusBadge } from '../Ui';

export interface ApprovalStatusProps {
  status: string;
  approvedAt?: string | null;
  compact?: boolean;
}

export function ApprovalStatus({ status, approvedAt, compact = false }: ApprovalStatusProps) {
  const normalized = String(status || 'pending').toLowerCase();
  const label =
    normalized === 'approved'
      ? 'Clinician Approved'
      : normalized === 'rejected'
      ? 'Rejected'
      : 'Pending Clinical Review';

  return (
    <View style={localStyles.row}>
      <StatusBadge status={normalized} label={label} size={compact ? 'compact' : 'regular'} />
      {approvedAt && normalized === 'approved' ? (
        <Text style={localStyles.timestamp}>{prettyDate(approvedAt)}</Text>
      ) : null}
    </View>
  );
}

const localStyles = StyleSheet.create({
  row: {
    flexDirection: 'row',
    flexWrap: 'wrap',
    alignItems: 'center',
    gap: space.sm,
  },
  timestamp: {
    ...typographyStyles.caption,
    color: colors.textSecondary,
    fontSize: typography.size.tiny,
  },
});
