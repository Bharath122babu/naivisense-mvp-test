/**
 * NaiviSense Reusable UI Component System
 *
 * Unified entry point exporting both the Step 02 clinical component suite
 * (Button, Card, FormField, SelectField, DateField, StatusBadge, Avatar, UserIdentity,
 * PageHeader, SectionHeader, BottomSheet, ConfirmationDialog, ProgressIndicator, Divider,
 * SkeletonPlaceholder, EmptyState, ErrorState, LoadingIndicator) and 100% backward-compatible
 * legacy aliases (Action, Panel, Input, Tag, AppHeader, SectionHeading, Empty, LoadState, styles).
 */

export * from './ui/specs';
export { styles } from './ui/styles';

export {
  Action,
  Button,
  IconButton,
  type ActionProps,
  type ButtonProps,
  type IconButtonProps,
  type IconButtonVariant,
} from './ui/Button';

export {
  Card,
  Panel,
  Surface,
  type CardProps,
  type SurfaceLevel,
  type SurfaceProps,
} from './ui/Card';

export {
  Avatar,
  Badge,
  StatusBadge,
  Tag,
  UserIdentity,
  type AvatarProps,
  type StatusBadgeProps,
  type TagProps,
  type Tone,
  type UserIdentityProps,
} from './ui/BadgeAndIdentity';

export {
  DateField,
  FormField,
  Input,
  SearchField,
  SearchInput,
  SelectField,
  type DateFieldProps,
  type FormFieldProps,
  type SearchFieldProps,
  type SelectFieldProps,
  type SelectOption,
} from './ui/FormFields';

export {
  ExpandableSection,
  type ExpandableSectionProps,
} from './ui/ExpandableSection';

export {
  SuccessFeedback,
  type SuccessFeedbackProps,
} from './ui/SuccessFeedback';

export {
  AppHeader,
  BottomSheet,
  ConfirmationDialog,
  Divider,
  Empty,
  EmptyState,
  ErrorState,
  Heading,
  InlineError,
  Labeled,
  LoadingIndicator,
  LoadingSkeleton,
  LoadState,
  NoticeBanner,
  PageHeader,
  ProgressIndicator,
  RecordRow,
  Screen,
  SectionHeader,
  SectionHeading,
  SkeletonPlaceholder,
  type BottomSheetProps,
  type ConfirmationDialogProps,
  type PageHeaderProps,
  type SectionHeaderProps,
} from './ui/FeedbackAndChrome';
