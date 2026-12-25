// Template example: a UI component library project.
// Copied from the shape ui-forge proved in its own repo (look / states /
// checks). The fields are repo vocabulary; domain-ts core knows nothing
// about them until this PROFILE declares them.
import { makeDsl, type Def, type Profile } from "../src/dsl.ts";

export interface ComponentFields {
	readonly status: "live" | "stub";
	readonly look: readonly string[];
	readonly states: readonly { readonly event: string; readonly state: string }[];
	readonly checks: readonly { readonly file: string; readonly assertion: string }[];
}

// The typed extension, spelled out: one parameter, status included.
// Def<ComponentFields> requires every node below (children included)
// to carry look/states/checks.
export type ComponentDef = Def<ComponentFields>;

export const LABELS: Record<ComponentFields["status"], string> = { live: "available", stub: "placeholder" };

export const PROFILE: Profile = {
	look: { kind: "list", required: true },
	states: { kind: "list", required: true },
	checks: { kind: "list", drift: "exists", required: true },
};

const { area, feature, defineMap } = makeDsl<ComponentFields>();

export const map = defineMap({
	controls: area("Controls", {
		button: feature({
			status: "live",
			does: "the primary action button: label, disabled state, press feedback",
			ui: { file: "src/components/Button.tsx", symbol: "Button" },
			look: ["type-scale", "colour-token", "state-visual"],
			states: [
				{ event: "hover", state: "hovered" },
				{ event: "click", state: "pressed" },
				{ event: "disabled", state: "disabled" },
			],
			checks: [
				{
					file: "test/button.test.ts",
					assertion: "pressed shows the filled background and the label stays on one line",
				},
			],
			expect: "a disabled button does not fire click and renders at reduced contrast",
			children: {
				"button-icon": feature({
					status: "live",
					does: "optional leading icon slot, aligned to the text baseline",
					ui: { file: "src/components/Button.tsx", symbol: "ButtonIcon" },
					look: ["icon-align"],
					states: [{ event: "icon set", state: "aligned" }],
					checks: [
						{
							file: "test/button.test.ts",
							assertion: "icon and label share one baseline at every text size",
						},
					],
					expect: "with no icon the label alone stays centered",
				}),
			},
		}),
		input: feature({
			status: "stub",
			does: "text input with label, hint and error slots (not built yet)",
			ui: "src/components/Input.tsx",
			look: ["type-scale"],
			states: [{ event: "focus", state: "focused" }],
			checks: [
				{
					file: "test/input.test.ts",
					assertion: "error state appears only after blur with invalid content",
				},
			],
			expect: "placeholder text is not used as the accessible name",
		}),
	}),
});
