import React, { useMemo, useState } from 'react';
import {
  Pressable,
  StyleSheet,
  Text,
  TextInput,
  View,
  type KeyboardTypeOptions,
  type ReturnKeyTypeOptions,
  type StyleProp,
  type TextStyle,
  type ViewStyle,
} from 'react-native';
import {
  borders,
  colors,
  componentDimensions,
  radius,
  space,
  typography,
  typographyStyles,
} from '../../theme/tokens';
import { Icon, type IconName } from '../Icons';
import { IconButton } from './Button';
import { BottomSheet } from './FeedbackAndChrome';
import { isValidIsoDateString, resolveInputVariant, type FieldType } from './specs';
import { styles } from './styles';

export interface FormFieldProps {
  label?: string;
  value: string;
  onChange?: (value: string) => void;
  onChangeText?: (value: string) => void;
  type?: FieldType;
  placeholder?: string;
  hint?: string;
  helperText?: string;
  error?: string | null;
  required?: boolean;
  disabled?: boolean;
  editable?: boolean;
  secure?: boolean;
  showPasswordToggle?: boolean;
  multiline?: boolean;
  numberOfLines?: number;
  maxLength?: number;
  icon?: IconName;
  rightElement?: React.ReactNode;
  keyboardType?: KeyboardTypeOptions;
  autoCapitalize?: 'none' | 'sentences' | 'words' | 'characters';
  autoCorrect?: boolean;
  returnKeyType?: ReturnKeyTypeOptions;
  onSubmitEditing?: () => void;
  accessibilityLabel?: string;
  accessibilityHint?: string;
  style?: StyleProp<TextStyle>;
  containerStyle?: StyleProp<ViewStyle>;
}

/**
 * Standardized NaiviSense FormField / Input component.
 * Supports text, email, phone, password (with accessible visibility toggle), numeric,
 * and multiline variants with consistent focus rings, disabled surfaces, required marks,
 * helper text, and accessible validation alerts.
 */
export function FormField({
  label,
  value,
  onChange,
  onChangeText,
  type = 'text',
  placeholder,
  hint,
  helperText,
  error,
  required = false,
  disabled = false,
  editable = true,
  secure,
  showPasswordToggle,
  multiline,
  numberOfLines,
  maxLength,
  icon,
  rightElement,
  keyboardType,
  autoCapitalize,
  autoCorrect,
  returnKeyType,
  onSubmitEditing,
  accessibilityLabel,
  accessibilityHint,
  style,
  containerStyle,
}: FormFieldProps) {
  const [isFocused, setIsFocused] = useState(false);
  const [passwordRevealed, setPasswordRevealed] = useState(false);

  const spec = resolveInputVariant(type);
  const isPasswordType = type === 'password';
  const toggleEnabled = showPasswordToggle ?? isPasswordType;

  const isMultiline = multiline ?? spec.multiline;
  const effectiveSecure = isPasswordType
    ? !passwordRevealed
    : secure !== undefined
      ? secure && !passwordRevealed
      : false;
  const isEditable = !disabled && editable;
  const resolvedIcon = icon ?? spec.defaultIcon;
  const resolvedKeyboardType = keyboardType ?? spec.keyboardType;
  const resolvedAutoCap = autoCapitalize ?? spec.autoCapitalize;
  const resolvedAutoCorrect = autoCorrect ?? (!isPasswordType && !secure && type !== 'email');

  const handleChange = (next: string) => {
    onChange?.(next);
    onChangeText?.(next);
  };

  const hasLabelRow = Boolean((label && label.trim().length > 0) || hint || required);

  return (
    <View style={[styles.inputContainer, containerStyle]}>
      {hasLabelRow ? (
        <View style={styles.inputLabelRow}>
          <Text style={styles.fieldLabel}>
            {label ?? ''}
            {required ? <Text style={styles.fieldRequiredMark}> *</Text> : null}
          </Text>
          {hint ? <Text style={styles.inputHint}>{hint}</Text> : null}
        </View>
      ) : null}

      <View
        style={[
          styles.inputWrapper,
          isFocused && isEditable && styles.inputWrapperFocused,
          Boolean(error) && styles.inputWrapperError,
          !isEditable && styles.inputWrapperDisabled,
          isMultiline && styles.inputWrapperMultiline,
        ]}
      >
        {resolvedIcon ? (
          <View style={[styles.inputLeadingIcon, isMultiline && { marginTop: space.xs }]}>
            <Icon
              name={resolvedIcon}
              size={18}
              color={error ? colors.error : isFocused ? colors.accent : colors.textSubtle}
            />
          </View>
        ) : null}

        <TextInput
          accessibilityLabel={accessibilityLabel ?? (label || placeholder || 'Input field')}
          accessibilityHint={accessibilityHint}
          accessibilityState={{ disabled: !isEditable }}
          editable={isEditable}
          value={value}
          onChangeText={handleChange}
          onFocus={() => setIsFocused(true)}
          onBlur={() => setIsFocused(false)}
          placeholder={placeholder}
          placeholderTextColor={colors.textSubtle}
          secureTextEntry={effectiveSecure}
          keyboardType={resolvedKeyboardType}
          multiline={isMultiline}
          numberOfLines={isMultiline ? (numberOfLines ?? 4) : numberOfLines}
          maxLength={maxLength}
          autoCapitalize={resolvedAutoCap}
          autoCorrect={resolvedAutoCorrect}
          autoComplete={spec.autoComplete}
          returnKeyType={returnKeyType}
          onSubmitEditing={onSubmitEditing}
          style={[
            styles.input,
            !isEditable && styles.inputDisabledText,
            isMultiline && styles.inputMultiline,
            style,
          ]}
        />

        {toggleEnabled ? (
          <View style={styles.inputTrailingAction}>
            <IconButton
              name={passwordRevealed ? 'eye-off' : 'eye'}
              variant="compact"
              size={18}
              accessibilityLabel={passwordRevealed ? 'Hide password' : 'Show password'}
              onPress={() => setPasswordRevealed((prev) => !prev)}
              color={colors.textSecondary}
              disabled={!isEditable}
            />
          </View>
        ) : rightElement ? (
          <View style={styles.inputTrailingAction}>{rightElement}</View>
        ) : null}
      </View>

      {error ? (
        <View style={styles.inputErrorRow}>
          <Icon name="alert-circle" size={13} color={colors.error} />
          <Text accessibilityRole="alert" style={styles.inputErrorText}>
            {error}
          </Text>
        </View>
      ) : helperText ? (
        <Text style={styles.inputHelperText}>{helperText}</Text>
      ) : null}
    </View>
  );
}

/**
 * Backward-compatible Input component preserving every existing prop signature.
 */
export function Input(props: FormFieldProps) {
  return <FormField {...props} />;
}

export interface SearchFieldProps {
  value: string;
  onChange?: (query: string) => void;
  onChangeText?: (query: string) => void;
  placeholder?: string;
  disabled?: boolean;
  autoFocus?: boolean;
  accessibilityLabel?: string;
  onSubmit?: () => void;
  style?: StyleProp<ViewStyle>;
}

/** Search input with search icon, active Clinical Teal border, and 44px touch-friendly clear button */
export function SearchField({
  value,
  onChange,
  onChangeText,
  placeholder = 'Search records…',
  disabled = false,
  autoFocus = false,
  accessibilityLabel,
  onSubmit,
  style,
}: SearchFieldProps) {
  const [focused, setFocused] = useState(false);

  const handleQuery = (next: string) => {
    onChange?.(next);
    onChangeText?.(next);
  };

  return (
    <View
      style={[
        styles.searchContainer,
        focused && !disabled && styles.searchContainerFocused,
        disabled && styles.inputWrapperDisabled,
        style,
      ]}
    >
      <Icon
        name="search"
        size={18}
        color={focused ? colors.accent : colors.textSecondary}
      />
      <TextInput
        accessibilityLabel={accessibilityLabel ?? placeholder}
        accessibilityState={{ disabled }}
        editable={!disabled}
        autoFocus={autoFocus}
        value={value}
        onChangeText={handleQuery}
        onFocus={() => setFocused(true)}
        onBlur={() => setFocused(false)}
        onSubmitEditing={onSubmit}
        returnKeyType="search"
        placeholder={placeholder}
        placeholderTextColor={colors.textSubtle}
        style={[styles.searchInput, disabled && styles.inputDisabledText]}
        autoCapitalize="none"
        autoCorrect={false}
      />
      {value && !disabled ? (
        <Pressable
          accessibilityRole="button"
          accessibilityLabel="Clear search"
          hitSlop={{ top: 4, bottom: 4, left: 4, right: 4 }}
          onPress={() => handleQuery('')}
          style={({ pressed }) => [styles.clearSearchBtn, pressed && styles.pressedState]}
        >
          <Icon name="x" size={componentDimensions.iconSize.sm} color={colors.textSecondary} />
        </Pressable>
      ) : null}
    </View>
  );
}

export const SearchInput = SearchField;

export interface SelectOption<T extends string = string> {
  label: string;
  value: T;
  description?: string;
  disabled?: boolean;
}

export interface SelectFieldProps<T extends string = string> {
  label: string;
  value: T | null | undefined;
  options: readonly SelectOption<T>[];
  onSelect: (value: T, option: SelectOption<T>) => void;
  placeholder?: string;
  sheetTitle?: string;
  sheetSubtitle?: string;
  searchable?: boolean;
  hint?: string;
  helperText?: string;
  error?: string | null;
  required?: boolean;
  disabled?: boolean;
  leadingIcon?: IconName;
  accessibilityLabel?: string;
  containerStyle?: StyleProp<ViewStyle>;
}

/**
 * Accessible SelectField using BottomSheet picker across Mobile, Tablet, and Web.
 */
export function SelectField<T extends string = string>({
  label,
  value,
  options,
  onSelect,
  placeholder = 'Select an option…',
  sheetTitle,
  sheetSubtitle,
  searchable,
  hint,
  helperText,
  error,
  required = false,
  disabled = false,
  leadingIcon,
  accessibilityLabel,
  containerStyle,
}: SelectFieldProps<T>) {
  const [open, setOpen] = useState(false);
  const [query, setQuery] = useState('');

  const selectedOption = useMemo(
    () => options.find((opt) => opt.value === value) ?? null,
    [options, value]
  );

  const showSearch = searchable ?? options.length > 6;
  const filteredOptions = useMemo(() => {
    const q = query.trim().toLowerCase();
    if (!q) return options;
    return options.filter(
      (opt) =>
        opt.label.toLowerCase().includes(q) ||
        (opt.description && opt.description.toLowerCase().includes(q))
    );
  }, [options, query]);

  const handleClose = () => {
    setOpen(false);
    setQuery('');
  };

  return (
    <View style={[styles.inputContainer, containerStyle]}>
      <View style={styles.inputLabelRow}>
        <Text style={styles.fieldLabel}>
          {label}
          {required ? <Text style={styles.fieldRequiredMark}> *</Text> : null}
        </Text>
        {hint ? <Text style={styles.inputHint}>{hint}</Text> : null}
      </View>

      <Pressable
        accessibilityRole="button"
        accessibilityLabel={accessibilityLabel ?? `${label}${selectedOption ? `, selected ${selectedOption.label}` : ''}`}
        accessibilityState={{ disabled, expanded: open }}
        disabled={disabled}
        onPress={() => {
          if (!disabled) setOpen(true);
        }}
        style={({ pressed }) => [
          styles.inputWrapper,
          open && !disabled && styles.inputWrapperFocused,
          Boolean(error) && styles.inputWrapperError,
          disabled && styles.inputWrapperDisabled,
          pressed && !disabled && styles.pressedState,
        ]}
      >
        {leadingIcon ? (
          <View style={styles.inputLeadingIcon}>
            <Icon name={leadingIcon} size={18} color={open ? colors.accent : colors.textSubtle} />
          </View>
        ) : null}
        <Text
          style={[
            localStyles.selectTriggerText,
            !selectedOption && localStyles.selectPlaceholder,
            disabled && styles.inputDisabledText,
          ]}
          numberOfLines={1}
        >
          {selectedOption ? selectedOption.label : placeholder}
        </Text>
        <Icon
          name={open ? 'chevron-up' : 'chevron-down'}
          size={18}
          color={disabled ? colors.textSubtle : colors.textSecondary}
        />
      </Pressable>

      {error ? (
        <View style={styles.inputErrorRow}>
          <Icon name="alert-circle" size={13} color={colors.error} />
          <Text accessibilityRole="alert" style={styles.inputErrorText}>
            {error}
          </Text>
        </View>
      ) : helperText ? (
        <Text style={styles.inputHelperText}>{helperText}</Text>
      ) : null}

      <BottomSheet
        visible={open}
        onClose={handleClose}
        title={sheetTitle ?? label}
        subtitle={sheetSubtitle}
      >
        {showSearch ? (
          <SearchField
            value={query}
            onChange={setQuery}
            placeholder="Filter options…"
            style={{ marginBottom: space.md }}
          />
        ) : null}
        <View style={localStyles.optionList}>
          {filteredOptions.length === 0 ? (
            <Text style={localStyles.emptyOptions}>No matching options found.</Text>
          ) : (
            filteredOptions.map((option) => {
              const selected = option.value === value;
              return (
                <Pressable
                  key={option.value}
                  accessibilityRole="button"
                  accessibilityState={{ selected, disabled: Boolean(option.disabled) }}
                  disabled={option.disabled}
                  onPress={() => {
                    onSelect(option.value, option);
                    handleClose();
                  }}
                  style={({ pressed }) => [
                    localStyles.optionRow,
                    selected && localStyles.optionRowSelected,
                    option.disabled && { opacity: 0.45 },
                    pressed && !option.disabled && styles.pressedState,
                  ]}
                >
                  <View style={{ flex: 1 }}>
                    <Text
                      style={[
                        localStyles.optionLabel,
                        selected && localStyles.optionLabelSelected,
                      ]}
                    >
                      {option.label}
                    </Text>
                    {option.description ? (
                      <Text style={localStyles.optionDescription}>{option.description}</Text>
                    ) : null}
                  </View>
                  {selected ? (
                    <Icon name="check" size={18} color={colors.accent} />
                  ) : null}
                </Pressable>
              );
            })
          )}
        </View>
      </BottomSheet>
    </View>
  );
}

export interface DateFieldProps {
  label: string;
  value: string;
  onChange: (value: string) => void;
  placeholder?: string;
  hint?: string;
  helperText?: string;
  error?: string | null;
  required?: boolean;
  disabled?: boolean;
  allowTodayAction?: boolean;
  accessibilityLabel?: string;
  containerStyle?: StyleProp<ViewStyle>;
}

/**
 * Standardized clinical YYYY-MM-DD DateField with format verification and optional "Today" quick-fill.
 */
export function DateField({
  label,
  value,
  onChange,
  placeholder = 'YYYY-MM-DD',
  hint,
  helperText = 'Format: YYYY-MM-DD',
  error,
  required = false,
  disabled = false,
  allowTodayAction = true,
  accessibilityLabel,
  containerStyle,
}: DateFieldProps) {
  const formatError =
    !error && value.trim().length >= 10 && !isValidIsoDateString(value.trim())
      ? 'Enter a valid calendar date in YYYY-MM-DD format.'
      : null;

  const setToday = () => {
    const now = new Date();
    const yyyy = now.getFullYear();
    const mm = String(now.getMonth() + 1).padStart(2, '0');
    const dd = String(now.getDate()).padStart(2, '0');
    onChange(`${yyyy}-${mm}-${dd}`);
  };

  return (
    <FormField
      label={label}
      value={value}
      onChange={onChange}
      placeholder={placeholder}
      hint={hint}
      helperText={helperText}
      error={error ?? formatError}
      required={required}
      disabled={disabled}
      icon="calendar"
      keyboardType="numbers-and-punctuation"
      autoCapitalize="none"
      autoCorrect={false}
      maxLength={10}
      accessibilityLabel={accessibilityLabel ?? `${label} date input`}
      containerStyle={containerStyle}
      rightElement={
        allowTodayAction && !disabled ? (
          <Pressable
            accessibilityRole="button"
            accessibilityLabel="Set date to today"
            hitSlop={{ top: 6, bottom: 6, left: 6, right: 6 }}
            onPress={setToday}
            style={({ pressed }) => [localStyles.todayChip, pressed && styles.pressedState]}
          >
            <Text style={localStyles.todayChipText}>Today</Text>
          </Pressable>
        ) : undefined
      }
    />
  );
}

const localStyles = StyleSheet.create({
  selectTriggerText: {
    flex: 1,
    fontFamily: typography.fontFamily.regular,
    fontSize: typography.size.callout,
    color: colors.textPrimary,
    paddingVertical: space.md,
  },
  selectPlaceholder: {
    color: colors.textSubtle,
  },
  optionList: {
    gap: space.sm,
  },
  optionRow: {
    flexDirection: 'row',
    alignItems: 'center',
    gap: space.md,
    paddingVertical: space.md,
    paddingHorizontal: space.md,
    borderRadius: radius.md,
    borderWidth: borders.thin,
    borderColor: colors.borderSubtle,
    backgroundColor: colors.surface,
    minHeight: componentDimensions.buttonHeight.default,
  },
  optionRowSelected: {
    backgroundColor: colors.surfaceSoftTeal,
    borderColor: colors.accentBorder,
  },
  optionLabel: {
    ...typographyStyles.cardTitle,
    fontWeight: typography.weight.medium,
  },
  optionLabelSelected: {
    color: colors.accentDeep,
    fontWeight: typography.weight.semibold,
  },
  optionDescription: {
    ...typographyStyles.caption,
    marginTop: 2,
  },
  emptyOptions: {
    ...typographyStyles.bodySecondary,
    textAlign: 'center',
    paddingVertical: space.xl,
  },
  todayChip: {
    backgroundColor: colors.surfaceSecondary,
    borderColor: colors.primaryBorder,
    borderWidth: borders.thin,
    borderRadius: radius.chip,
    paddingHorizontal: space.sm,
    paddingVertical: 5,
  },
  todayChipText: {
    fontFamily: typography.fontFamily.semibold,
    fontSize: typography.size.tiny,
    fontWeight: typography.weight.semibold,
    color: colors.primary,
  },
});
