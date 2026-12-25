export const WIRE_V3_VERSION: 3;

export interface SpringConfig {
  stiffness?: number;
  damping?: number;
  mass?: number;
}

export function evaluateAnalyticSpring(
  from: number,
  to: number,
  elapsedSec: number,
  config?: SpringConfig,
): number;

export interface ActionEvent {
  type: "dengui.action";
  node: number;
  action: string;
}

export interface InputEvent {
  type: "dengui.input";
  node: number;
  action: string;
  value: string;
}

export type PrimitiveEvent = ActionEvent | InputEvent;

export function actionEvent(action: string, nodeId: number): ActionEvent;
export function inputEvent(action: string, nodeId: number, value: string): InputEvent;

export interface WireV3Message {
  version: 3;
  rev: number;
  ops: Array<Record<string, unknown>>;
}

export interface PrimitiveTreeOptions {
  document?: Document;
  onAction?: ((event: PrimitiveEvent) => void) | null;
  onCustomSlot?: ((el: HTMLElement, slotKind: string, sliceKey: string, nodeId: number, sliceData?: unknown) => void) | null;
}

export class PrimitiveTree {
  constructor(rootElement: HTMLElement, options?: PrimitiveTreeOptions);
  readonly rev: number;
  readonly nodeCount: number;
  children(id?: number): number[];
  element(id: number): Element;
  applyMessage(message: WireV3Message): void;
  dispose(): void;
}
