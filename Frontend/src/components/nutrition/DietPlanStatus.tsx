import React from 'react';
import { StatusBadge } from '../Ui';

export interface DietPlanStatusProps {
  status: string;
  label?: string;
  compact?: boolean;
}

export function DietPlanStatus({ status, label, compact = true }: DietPlanStatusProps) {
  const normalized = String(status || 'inactive').toLowerCase();
  const resolvedLabel =
    label ??
    (normalized === 'active'
      ? 'Active Plan'
      : normalized === 'draft'
      ? 'Draft Pending Review'
      : normalized === 'expired'
      ? 'Past Plan'
      : normalized === 'requested'
      ? 'Requested'
      : normalized === 'accepted'
      ? 'Accepted'
      : normalized === 'in_progress'
      ? 'In Progress'
      : normalized === 'completed'
      ? 'Completed'
      : normalized.replace(/_/g, ' '));

  const badgeStatus =
    normalized === 'expired'
      ? 'inactive'
      : normalized === 'draft'
      ? 'pending'
      : normalized;

  return (
    <StatusBadge
      status={badgeStatus}
      label={resolvedLabel}
      size={compact ? 'compact' : 'regular'}
    />
  );
}
