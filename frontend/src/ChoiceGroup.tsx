export type Choice = { value: string; label: string };

export const levelOptions: Choice[] = [
  { value: 'INTERN', label: 'Intern' }, { value: 'JUNIOR', label: 'Junior' },
  { value: 'MIDDLE', label: 'Middle' }, { value: 'SENIOR', label: 'Senior' },
];

export const languageOptions: Choice[] = [
  { value: 'RUSSIAN', label: 'Русский' }, { value: 'ENGLISH', label: 'English' },
  { value: 'KAZAKH', label: 'Қазақша' }, { value: 'KAZAKH_RUSSIAN_MIXED', label: 'Қазақша + Русский' },
];

type Props = {
  legend: string;
  name: string;
  options: Choice[];
  disabled?: boolean;
  /** Uncontrolled: the value is read from FormData on submit. */
  defaultValue?: string;
  /** Controlled: pass value together with onChange. */
  value?: string;
  onChange?: (value: string) => void;
};

/** A group of radio buttons shown as selectable chips. Works with keyboard arrows like any radio group. */
export function ChoiceGroup({ legend, name, options, disabled, defaultValue, value, onChange }: Props) {
  const controlled = value !== undefined;
  return (
    <fieldset className="choice-group" disabled={disabled}>
      <legend>{legend}</legend>
      <div className="choice-options">
        {options.map((option) => (
          <label className="choice" key={option.value}>
            <input type="radio" name={name} value={option.value}
              {...(controlled
                ? { checked: option.value === value, onChange: () => onChange?.(option.value) }
                : { defaultChecked: option.value === defaultValue })} />
            <span>{option.label}</span>
          </label>
        ))}
      </div>
    </fieldset>
  );
}
