/// <reference types="nativewind/types" />

// TS 6 checks side-effect imports (`import "./global.css"`); Metro/NativeWind handles the file.
declare module "*.css";
