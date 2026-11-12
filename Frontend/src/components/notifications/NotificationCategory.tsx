import React from 'react';
import type { Notice } from '../../data/domain';
import { Tag } from '../Ui';
import { classifyNotification } from './notificationSpecs';

export interface NotificationCategoryProps {
  notice: Pick<Notice, 'type'>;
}

export function NotificationCategory({ notice }: NotificationCategoryProps) {
  const meta = classifyNotification(notice);
  return (
    <Tag tone={meta.tone} icon={meta.icon} size="compact">
      {meta.label}
    </Tag>
  );
}
