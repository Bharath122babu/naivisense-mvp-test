import React from 'react';
import { StyleSheet, Text, View } from 'react-native';
import type { AiDraftRecord, Role } from '../../data/domain';
import { prettyDate } from '../../data/domain';
import { borders, colors, space, typography, typographyStyles } from '../../theme/tokens';
import { Button, Card, NoticeBanner, Tag } from '../Ui';
import { AIResponseSection } from './AIResponseSection';
import { ApprovalStatus } from './ApprovalStatus';
import {
  draftTypeLabel,
  formatAiDraftSections,
  resolveAiDraftApprovalRoute,
} from './aiSpecs';

export interface ClinicalDraftCardProps {
  draft: AiDraftRecord;
  role?: Role | string;
  childName?: string;
  busy?: boolean;
  onApproveDraft?: (draft: AiDraftRecord) => void;
  onOpenPlanWorkflow?: (childId: string, tab: 'home_plan' | 'diet') => void;
}

export function ClinicalDraftCard({
  draft,
  role,
  childName,
  busy = false,
  onApproveDraft,
  onOpenPlanWorkflow,
}: ClinicalDraftCardProps) {
  const sections = React.useMemo(
    () => formatAiDraftSections(draft.structured_content),
    [draft.structured_content]
  );
  const approvalRoute = resolveAiDraftApprovalRoute(role, draft.type, draft.status);

  return (
    <Card
      variant="clinical"
      style={
        draft.status === 'pending' ? localStyles.pendingBorder : localStyles.approvedBorder
      }
    >
      <View style={localStyles.headerRow}>
        <View style={localStyles.titleCol}>
          <View style={localStyles.badgesRow}>
            <Tag tone="blue" size="compact">
              {draftTypeLabel(draft.type)}
            </Tag>
            {draft.model_used ? (
              <Tag tone="neutral" size="compact">
                {draft.model_used}
              </Tag>
            ) : null}
          </View>
          {childName ? <Text style={localStyles.childName}>{childName}</Text> : null}
          {draft.created_at ? (
            <Text style={localStyles.metaText}>Generated {prettyDate(draft.created_at)}</Text>
          ) : null}
        </View>
        <ApprovalStatus status={draft.status} approvedAt={draft.approved_at} compact />
      </View>

      {sections.length > 0 ? (
        <View style={localStyles.sectionsList}>
          {sections.map((section) => (
            <AIResponseSection
              key={section.key}
              title={section.title}
              paragraphs={section.paragraphs}
              bullets={section.bullets}
              tone={
                section.key.includes('safety')
                  ? 'warning'
                  : section.key.includes('summary') || section.key.includes('goal')
                  ? 'teal'
                  : 'neutral'
              }
              icon={
                section.key.includes('safety')
                  ? 'alert-triangle'
                  : section.key.includes('question')
                  ? 'info'
                  : 'file-text'
              }
            />
          ))}
        </View>
      ) : draft.content ? (
        <Text selectable style={localStyles.rawFallback}>
          {draft.content}
        </Text>
      ) : null}

      {approvalRoute === 'ai_draft' && onApproveDraft ? (
        <View style={localStyles.footerActions}>
          <Button
            label="Approve Clinical Draft"
            variant="primary"
            size="small"
            leadingIcon="check-circle"
            fullWidth={false}
            loading={busy}
            onPress={() => onApproveDraft(draft)}
          />
        </View>
      ) : null}

      {(approvalRoute === 'child_home_plan' || approvalRoute === 'child_diet_plan') &&
      onOpenPlanWorkflow ? (
        <View style={localStyles.planRouteBox}>
          <NoticeBanner
            tone="info"
            title="Plan Editor Approval Required"
            message={`Review, edit, and activate this ${
              approvalRoute === 'child_home_plan' ? 'home plan' : 'diet plan'
            } directly inside the child profile before publishing to caregivers.`}
          />
          <Button
            label={
              approvalRoute === 'child_home_plan'
                ? 'Open Home Plan Review'
                : 'Open Diet Plan Review'
            }
            variant="secondary"
            size="small"
            leadingIcon="chevron-right"
            fullWidth={false}
            onPress={() =>
              onOpenPlanWorkflow(
                draft.child_id,
                approvalRoute === 'child_home_plan' ? 'home_plan' : 'diet'
              )
            }
          />
        </View>
      ) : null}
    </Card>
  );
}

const localStyles = StyleSheet.create({
  pendingBorder: {
    borderLeftWidth: borders.thick + 1,
    borderLeftColor: colors.warning,
    gap: space.md,
  },
  approvedBorder: {
    gap: space.md,
  },
  headerRow: {
    flexDirection: 'row',
    justifyContent: 'space-between',
    alignItems: 'flex-start',
    flexWrap: 'wrap',
    gap: space.sm,
  },
  titleCol: {
    flex: 1,
    minWidth: 180,
    gap: space.xs,
  },
  badgesRow: {
    flexDirection: 'row',
    flexWrap: 'wrap',
    gap: space.xs,
  },
  childName: {
    ...typographyStyles.cardTitle,
    fontSize: typography.size.sub,
  },
  metaText: {
    ...typographyStyles.caption,
    fontSize: typography.size.tiny,
  },
  sectionsList: {
    gap: space.sm,
  },
  rawFallback: {
    ...typographyStyles.bodySecondary,
    color: colors.textPrimary,
  },
  footerActions: {
    flexDirection: 'row',
    justifyContent: 'flex-end',
    paddingTop: space.xs,
  },
  planRouteBox: {
    gap: space.sm,
    alignItems: 'flex-start',
  },
});
