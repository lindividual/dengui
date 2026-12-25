// Web Worker entrypoint for DengUI V3 Studio.
import * as studio from "../../_build/js/debug/build/demos/studio/studio.js";
import { attachDengV3Worker } from "./deng-v3-worker.js";

attachDengV3Worker(studio, self);
