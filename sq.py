import json
import random
import os
import sys

script_directory = os.path.dirname(os.path.abspath(sys.argv[0]))
print(f"Script directory: {script_directory}")

# Find all .shoquiz files in the directory
shoquiz_files = [f for f in os.listdir(script_directory) if f.endswith('.shoquiz')]

if not shoquiz_files:
    print("No Shoquiz data found. Get Shoquiz data by buying from who you got the program from.")
    sys.exit(1)

# Display a numbered list for selection
print("Select Shoquiz data:")
for i, filename in enumerate(shoquiz_files):
    print(f"{i + 1}. {filename}")

# Get valid user input
while True:
    try:
        choice = int(input("Enter the number of the file: ")) - 1
        if 0 <= choice < len(shoquiz_files):
            break
        else:
            print("Invalid selection.")
    except ValueError:
        print("Please enter a valid number.")

# Set the selected file
SHOQUIZ_FILE = os.path.join(script_directory, shoquiz_files[choice])
print(f"Selected file: {SHOQUIZ_FILE}")

def load_shoquiz(filename):
    """Loads a shoquiz file and returns its data."""
    try:
        with open(filename, "r", encoding="utf-8") as f:
            return json.load(f)
    except FileNotFoundError:
        print(f"Error: '{filename}' not found.")
        return None
    except json.JSONDecodeError:
        print(f"Error: '{filename}' is not a valid JSON file.")
        return None

def study_mode(data):
    """Shows all meanings for studying."""
    print("\nStudy Mode:")
    for shoresh, details in data["questions"].items():
        meanings = ", ".join(details["answers"])
        print(f"{shoresh}: {meanings}")
    input("\nPress Enter to return to the launcher...")

def quiz_mode(data):
    """Starts the quiz mode with randomized questions."""
    questions = list(data["questions"].items())
    random.shuffle(questions)
    incorrect_answers = {}

    print("\n Quiz Mode:")
    for shoresh, details in questions:
        prompt = random.choice(details["prompts"])
        correct_answers = details["answers"]

        user_answer = input(f"{prompt} ").strip().lower()
        if any(user_answer == ans.lower() for ans in correct_answers):
            print("Correct!\n")
        else:
            print(f"Incorrect. Correct answers: {', '.join(correct_answers)}\n")
            incorrect_answers[shoresh] = (user_answer, correct_answers)

    print("\nQuiz Results")
    if incorrect_answers:
        print("Incorrect Answers:")
        for shoresh, (given, correct) in incorrect_answers.items():
            print(f"{shoresh}: You said '{given}', correct answers: {', '.join(correct)}")
    else:
        print("Perfect score! Great job!")

    input("\nPress Enter to return to the launcher...")

def launcher():
    """Main menu for selecting study or quiz mode."""
    data = load_shoquiz(SHOQUIZ_FILE)
    if not data:
        return

    while True:
        print("\n=== ShoQuiz Launcher ===")
        print("1. Study Mode")
        print("2. Quiz Mode")
        print("3. Exit")
        choice = input("Select an option: ").strip()

        if choice == "1":
            study_mode(data)
        elif choice == "2":
            quiz_mode(data)
        elif choice == "3":
            print("done")
            break
        else:
            print("Invalid choice, try again.")

if __name__ == "__main__":
    launcher()