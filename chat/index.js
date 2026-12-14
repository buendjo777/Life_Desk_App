import notes from "./notes.json" with { type: "json" };
import { chat } from "./chat.js";
export default chat(notes);
